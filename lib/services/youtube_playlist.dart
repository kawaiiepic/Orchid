import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'music_library.dart';

/// Reads public playlist metadata only. Playback still uses Orchid's sources.
class YouTubePlaylistService {
  final http.Client? _client;
  YouTubePlaylistService({http.Client? client}) : _client = client;

  static String playlistId(String link) {
    final uri = Uri.tryParse(link.trim());
    const hosts = {
      'youtube.com',
      'www.youtube.com',
      'm.youtube.com',
      'music.youtube.com',
      'youtu.be'
    };
    final id = uri?.queryParameters['list'] ?? '';
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme) ||
        !hosts.contains(uri.host) ||
        !RegExp(r'^[\w-]{2,128}$').hasMatch(id)) {
      throw const FormatException(
          'Paste a YouTube or YouTube Music playlist link containing list=.');
    }
    if (id.startsWith('RD') || id == 'WL' || id == 'LL') {
      throw const FormatException(
          'Use a public or unlisted playlist, not a Mix or personal feed.');
    }
    return id;
  }

  Future<PlaylistImport> importPublicPlaylist(String link) async {
    final id = playlistId(link);
    final client = _client ?? http.Client();
    try {
      final url =
          Uri.https('www.youtube.com', '/playlist', {'list': id, 'hl': 'en'});
      final html = await _body(client.get(url));
      const marker = 'var ytInitialData = ';
      final start = html.indexOf(marker);
      final end = html.indexOf(';</script>', start < 0 ? 0 : start);
      if (start < 0 || end < 0) {
        throw const FormatException(
            'YouTube did not return a playlist. Check the link and its visibility.');
      }
      final data = jsonDecode(html.substring(start + marker.length, end));
      final title =
          _text(data['metadata']?['playlistMetadataRenderer']?['title']);
      if (title.isEmpty) {
        throw const FormatException(
            'Playlist unavailable. Make sure it is public or unlisted.');
      }
      final owner = _find(data['sidebar'], 'videoOwnerRenderer');
      final creator = _text(owner?['title']);
      // Only inspect the playlist section, not sidebar or recommended videos.
      final sections =
          _find(data['contents'], 'sectionListRenderer')?['contents'];
      final first = sections is List ? sections.firstOrNull : null;
      var rows = _find(first, 'playlistVideoListRenderer')?['contents'] ??
          first?['itemSectionRenderer']?['contents'];
      final songs = <String, SavedSong>{};
      final tokens = <String>{};
      final version = RegExp(r'"INNERTUBE_CLIENT_VERSION"\s*:\s*"([^"]+)"')
          .firstMatch(html)
          ?.group(1);
      while (rows is List) {
        for (final row in rows.whereType<Map>()) {
          final song = _song(row);
          if (song != null) songs.putIfAbsent(song.key, () => song);
        }
        final continuation = _find(rows, 'continuationItemViewModel') ??
            _find(rows, 'continuationItemRenderer');
        if (continuation == null) break;
        final command = _find(continuation, 'continuationCommand');
        final token = command?['token'] ??
            _find(
                command?['innertubeCommand'], 'continuationCommand')?['token'];
        if (token is! String || !tokens.add(token) || version == null) {
          throw const FormatException(
              'Could not load the rest of the playlist.');
        }
        final next = await _body(
            client.post(Uri.https('www.youtube.com', '/youtubei/v1/browse'),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({
                  'context': {
                    'client': {
                      'clientName': 'WEB',
                      'clientVersion': version,
                      'hl': 'en'
                    }
                  },
                  'continuation': token,
                })));
        rows = _find(jsonDecode(next), 'appendContinuationItemsAction')?[
            'continuationItems'];
        if (rows is! List) {
          throw const FormatException(
              'Could not load the rest of the playlist.');
        }
      }
      if (songs.isEmpty) {
        throw const FormatException(
            'No available songs found in this playlist.');
      }
      return PlaylistImport(title, songs.values.toList(),
          creator: creator.isEmpty ? 'YouTube' : creator);
    } on TimeoutException {
      throw const FormatException('YouTube timed out. Try again later.');
    } on http.ClientException {
      throw const FormatException(
          'Could not reach YouTube. Check your connection.');
    } finally {
      if (_client == null) client.close();
    }
  }

  static Future<String> _body(Future<http.Response> request) async {
    final response = await request.timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw FormatException('YouTube returned HTTP ${response.statusCode}.');
    }
    return utf8.decode(response.bodyBytes);
  }

  static Map? _find(dynamic node, String key) {
    if (node is Map && node[key] is Map) return node[key] as Map;
    if (node is! List && node is! Map) return null;
    for (final child in node is Map ? node.values : node as List) {
      final match = _find(child, key);
      if (match != null) return match;
    }
    return null;
  }

  static String _text(dynamic value) {
    if (value is String) return value.trim();
    if (value is! Map) return '';
    final runs = value['runs'];
    if (runs is List) return runs.map((r) => r['text']).join().trim();
    return _text(value['content'] ?? value['simpleText']);
  }

  // YouTube serves both its classic playlist rows and newer video lockups.
  static SavedSong? _song(Map row) {
    final video = row['playlistVideoRenderer'];
    final lockup = row['lockupViewModel'];
    if (video == null &&
        lockup?['contentType'] != 'LOCKUP_CONTENT_TYPE_VIDEO') {
      return null;
    }
    final id = video?['videoId'] ?? lockup?['contentId'];
    if (id is! String ||
        !RegExp(r'^[\w-]{11}$').hasMatch(id) ||
        video?['isPlayable'] == false) {
      return null;
    }
    final meta = lockup?['metadata']?['lockupMetadataViewModel'];
    var title = _text(video?['title'] ?? meta?['title']);
    if (title.isEmpty ||
        title == '[Deleted video]' ||
        title == '[Private video]') {
      return null;
    }
    final parts = _find(meta, 'contentMetadataViewModel')?['metadataRows'];
    final byline =
        parts is List && parts.isNotEmpty ? parts.first['metadataParts'] : null;
    var artist = _text(video?['shortBylineText'] ??
            (byline is List && byline.isNotEmpty ? byline.first['text'] : null))
        .replaceFirst(RegExp(r' - Topic$'), '');
    final split = RegExp(r'^(.+?)\s+[-–—]\s+(.+)$').firstMatch(title);
    if (split != null) {
      artist = split.group(1)!.trim();
      title = split.group(2)!.trim();
    }
    final time = _text(
        _find(lockup?['contentImage'], 'thumbnailBadgeViewModel')?['text']);
    final duration = int.tryParse('${video?['lengthSeconds']}') ??
        (RegExp(r'^\d+(?::\d\d){1,2}$').hasMatch(time)
            ? time.split(':').fold<int>(0, (s, n) => s * 60 + int.parse(n))
            : null);
    return SavedSong(title, artist.isEmpty ? 'YouTube' : artist,
        duration: duration,
        artwork: 'https://i.ytimg.com/vi/$id/hqdefault.jpg');
  }
}
