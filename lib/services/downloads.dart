import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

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
  Downloads(
      {this.root, this.clientFactory = http.Client.new, this.artworkLookup});
  final Future<String?> Function(SavedSong song)? artworkLookup;
  final Directory? root;
  final http.Client Function() clientFactory;
  Directory? _directory;
  final _songs = <String, (SavedSong, File, int)>{};
  final _active = <String, http.Client>{};
  final _coverClients = <String, http.Client>{};
  final _covers = <String, (File, int)>{};
  File? artworkFor(SavedSong song) => _covers[_key(song)]?.$1;
  static const _artworkLimit = 8 * 1024 * 1024;
  String? _account;
  Future<void>? _loading;
  Iterable<SavedSong> get songs => _songs.values.map((e) => e.$1);
  int get bytes =>
      _songs.values.fold<int>(0, (sum, e) => sum + e.$3) +
      _covers.values.fold<int>(0, (sum, e) => sum + e.$2);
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
    for (final client in _coverClients.values) {
      client.close();
    }
    _coverClients.clear();
    _covers.clear();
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
      final covers = <String, (File, int)>{};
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
          if (entry.path.endsWith('.cover')) {
            final size = await entry.length();
            if (size > 0 && size <= _artworkLimit) {
              covers[entry.uri.pathSegments.last.split('.').first] =
                  (entry, size);
            }
            continue;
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
      covers.removeWhere((key, _) => !loaded.containsKey(key));
      _covers.addAll(covers);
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
      _covers.remove(key);
      _coverClients.remove(key)?.close();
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

  /// Fill in artwork for downloads made before cover files were supported.
  /// Only called from the online library, never while restoring an offline session.
  Future<void> restoreArtwork() async {
    await _loading;
    final dir = _directory;
    if (dir == null) return;
    for (final key in _songs.keys.toList()) {
      if (dir != _directory) return;
      await _cacheArtwork(key);
    }
  }

  Future<void> _cacheArtwork(String key) async {
    final entry = _songs[key];
    if (entry == null ||
        _covers.containsKey(key) ||
        _coverClients.containsKey(key)) {
      return;
    }
    if (entry.$1.artwork?.trim().isNotEmpty != true && artworkLookup == null) {
      return;
    }
    final client = _coverClients[key] = clientFactory();
    final path = '${entry.$2.parent.path}/$key.cover';
    final temp = File('$path.${DateTime.now().microsecondsSinceEpoch}.part');
    bool current() => _coverClients[key] == client && _songs[key] == entry;
    try {
      final song = entry.$1;
      final direct = song.artwork?.trim() ?? '';
      final url = direct.isNotEmpty
          ? direct
          : await artworkLookup?.call(song).timeout(const Duration(seconds: 8));
      if (url == null || !current()) return;
      final uri = Uri.tryParse(url);
      if (uri == null ||
          !['https', 'http'].contains(uri.scheme) ||
          uri.host.isEmpty) {
        return;
      }
      final data =
          await _fetchArtwork(client, uri).timeout(const Duration(seconds: 8));
      if (data == null || !current()) return;
      await temp.writeAsBytes(data, flush: true);
      if (!current()) return;
      final file = await temp.rename(path);
      if (!current()) return;
      _covers[key] = (file, data.length);
      notifyListeners();
    } catch (_) {
      // A failed artwork request must never discard playable audio.
    } finally {
      if (_coverClients[key] == client) _coverClients.remove(key);
      client.close();
      try {
        if (await temp.exists()) await temp.delete();
      } on FileSystemException {/* Cleanup is retried at the next launch. */}
    }
  }

  Future<Uint8List?> _fetchArtwork(http.Client client, Uri uri) async {
    final response = await client.send(http.Request('GET', uri));
    if (response.statusCode != 200 ||
        (response.contentLength ?? 0) > _artworkLimit) {
      return null;
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (bytes.length + chunk.length > _artworkLimit) return null;
      bytes.add(chunk);
    }
    if (bytes.isEmpty ||
        (response.contentLength != null &&
            response.contentLength != bytes.length)) {
      return null;
    }
    final data = bytes.takeBytes();
    // Reject HTML, unknown encodings and oversized image dimensions before
    // retaining a cover from an external catalog.
    final buffer = await ui.ImmutableBuffer.fromUint8List(data);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        if (descriptor.width * descriptor.height > 16777216) return null;
        return data;
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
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
      if (_active[key] == client) {
        _songs[key] = (song, file, size);
        notifyListeners();
        await _cacheArtwork(key);
      }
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
    final cover = File('${entry.$2.parent.path}/$key.cover');
    _coverClients.remove(key)?.close();
    if (await entry.$2.exists()) await entry.$2.delete();
    if (_songs[key] == entry) {
      _songs.remove(key);
      _covers.remove(key);
    }
    notifyListeners();
    if (await metadata.exists()) await metadata.delete();
    if (await cover.exists()) await cover.delete();
  }
}
