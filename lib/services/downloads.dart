import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/addon.dart';
import 'music_library.dart';
import 'playback_failure.dart';

String downloadHash(String input) =>
    sha256.convert(utf8.encode(input)).toString();

/// Only committed files appear in the index. Never persist source URLs or
/// absolute paths, which can change when iOS relocates an app container.
class Downloads extends ChangeNotifier {
  Downloads({this.root, this.clientFactory = http.Client.new});
  final Directory? root;
  final http.Client Function() clientFactory;
  Directory? _directory;
  final _songs = <String, (SavedSong, File, int)>{};
  final _active = <String, http.Client>{};
  String? _account;
  Future<void>? _loading;
  Iterable<SavedSong> get songs => _songs.values.map((e) => e.$1);
  int get bytes => _songs.values.fold(0, (sum, e) => sum + e.$3);
  bool get available => _directory != null;

  static String _key(SavedSong song) => downloadHash(jsonEncode([
        song.artist,
        song.title,
        song.album ?? ''
      ].map((s) => s.trim().toLowerCase()).toList()));
  static SavedSong songOf(TrackResult track) =>
      SavedSong(track.title, track.artist,
          album: track.album,
          artwork: track.artworkUrl,
          duration: track.duration);
  bool contains(SavedSong song) => _songs.containsKey(_key(song));
  bool busy(SavedSong song) => _active.containsKey(_key(song));

  Future<void> select(String? account) {
    if (account == _account && _loading != null) return _loading!;
    for (final client in _active.values) {
      client.close();
    }
    _active.clear();
    _songs.clear();
    _directory = null;
    _account = account;
    notifyListeners();
    return _loading = account == null ? Future.value() : _load(account);
  }

  Future<void> _load(String account) async {
    try {
      final base = root ?? await getApplicationSupportDirectory();
      final dir =
          await Directory('${base.path}/downloads/${downloadHash(account)}')
              .create(recursive: true);
      final loaded = <String, (SavedSong, File, int)>{};
      await for (final entry in dir.list(followLinks: false)) {
        if (entry is! File) continue;
        try {
          // Reclaim interrupted transfers without touching another live
          // instance's recent staging files.
          if (entry.path.endsWith('.part') &&
              DateTime.now().difference(await entry.lastModified()).inDays >=
                  1) {
            await entry.delete();
          }
          if (!entry.path.endsWith('.json')) continue;
          final data =
              jsonDecode(await entry.readAsString()) as Map<String, dynamic>;
          final song = SavedSong.fromJson(data);
          final key = _key(song);
          final ext = data['format'];
          if (!entry.path.endsWith('$key.json') || !_formats.contains(ext)) {
            continue;
          }
          final file = File('${dir.path}/$key.$ext');
          final length = await file.length();
          if (length > 0 && length == data['bytes']) {
            loaded[key] = (song, file, length);
          }
        } catch (_) {
          continue;
        }
      }
      if (_account != account) return;
      _directory = dir;
      _songs.addAll(loaded);
      notifyListeners();
    } catch (_) {
      debugPrint('Orchid downloads storage unavailable');
    }
  }

  Future<StreamInfo?> lookup(TrackResult track) async {
    await _loading;
    final key = _key(songOf(track));
    final entry = _songs[key];
    if (entry == null) return null;
    try {
      if (await entry.$2.length() == entry.$3 && _songs[key] == entry) {
        return StreamInfo(
            url: entry.$2.path,
            format: entry.$2.path.split('.').last,
            via: 'Downloaded');
      }
    } on FileSystemException {/* The OS or user removed the file. */}
    if (_songs[key] == entry) {
      _songs.remove(key);
      notifyListeners();
    }
    return null;
  }

  static const _formats = {'flac', 'mp3', 'wav', 'ogg', 'm4a', 'aac'};
  static String? _format(List<int> bytes) {
    final head = latin1.decode(bytes);
    if (head.startsWith('fLaC')) return 'flac';
    if (head.startsWith('OggS')) return 'ogg';
    if (head.startsWith('RIFF') && head.startsWith('WAVE', 8)) return 'wav';
    if (head.startsWith('ftyp', 4)) return 'm4a';
    if (head.startsWith('ID3')) return 'mp3';
    if (bytes[0] == 255 && bytes[1] & 0xe0 == 0xe0) {
      return bytes[1] & 6 == 0 ? 'aac' : 'mp3';
    }
    return null;
  }

  Future<void> save(
      TrackResult track, Future<StreamInfo> Function() resolve) async {
    final dir = _directory;
    if (dir == null) {
      throw const PlaybackFailure('Device storage is unavailable.');
    }
    final song = songOf(track);
    final key = _key(song);
    if (busy(song) || contains(song)) return;
    final client = _active[key] = clientFactory();
    notifyListeners();
    final temp =
        File('${dir.path}/$key.${DateTime.now().microsecondsSinceEpoch}.part');
    const unsupported = PlaybackFailure(
        'This source does not offer a downloadable audio file.');
    try {
      final stream = await resolve().timeout(const Duration(seconds: 50));
      if (_active[key] != client) return;
      final uri = Uri.parse(stream.url);
      if (stream.quality?.toLowerCase() == 'preview' ||
          stream.url == track.previewUrl ||
          !['http', 'https'].contains(uri.scheme) ||
          uri.path.toLowerCase().endsWith('.m3u8')) {
        throw unsupported;
      }
      final response = await client
          .send(http.Request('GET', uri))
          .timeout(const Duration(seconds: 20));
      const limit = 512 * 1024 * 1024;
      if (response.statusCode != 200 || (response.contentLength ?? 0) > limit) {
        throw unsupported;
      }
      final header = <int>[];
      int size = 0;
      await response.stream.timeout(const Duration(seconds: 30)).map((chunk) {
        size += chunk.length;
        if (size > limit) throw unsupported;
        if (header.length < 12) header.addAll(chunk.take(12 - header.length));
        if (header.length == 12 && _format(header) == null) throw unsupported;
        return chunk;
      }).pipe(temp.openWrite());
      if (size < 44 ||
          (response.contentLength != null && size != response.contentLength)) {
        throw unsupported;
      }
      if (_active[key] != client) return;
      final ext = _format(header)!;
      final file = await temp.rename('${dir.path}/$key.$ext');
      try {
        await File('${dir.path}/$key.json').writeAsString(
            jsonEncode({
              ...song.toJson(),
              'format': ext,
              'bytes': size,
            }),
            flush: true);
      } catch (_) {
        await file.delete();
        rethrow;
      }
      if (_active[key] == client) _songs[key] = (song, file, size);
    } finally {
      client.close();
      if (_active[key] == client) _active.remove(key);
      notifyListeners();
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<void> remove(SavedSong song) async {
    final key = _key(song);
    final entry = _songs[key];
    if (entry == null) return;
    final metadata = File('${entry.$2.parent.path}/$key.json');
    if (await entry.$2.exists()) await entry.$2.delete();
    if (_songs[key] == entry) _songs.remove(key);
    notifyListeners();
    if (await metadata.exists()) await metadata.delete();
  }
}
