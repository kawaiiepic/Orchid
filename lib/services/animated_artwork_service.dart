import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AnimatedArtwork {
  final String? square;
  final String? portrait;
  const AnimatedArtwork({this.square, this.portrait});

  String? select({required bool cinema, required Set<String> failed}) {
    for (final url in cinema ? [portrait, square] : [square, portrait]) {
      if (url != null && !failed.contains(url)) return url;
    }
    return null;
  }
}

class ArtworkPreference {
  static const key = 'orchid_animated_artwork_enabled';
  static Future<bool> read() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(key) ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> write(bool enabled) async {
    try {
      await (await SharedPreferences.getInstance()).setBool(key, enabled);
    } catch (_) {}
  }
}

/// Public Apple Music animated cover lookup, separate from Spotify Canvas.
/// The service returns HLS playlists, not downloadable video files.
class AnimatedArtworkService {
  static final AnimatedArtworkService instance =
      AnimatedArtworkService.withClient(http.Client());
  AnimatedArtworkService.withClient(this._client);
  final http.Client _client;

  final Map<(String, String), AnimatedArtwork> _cache = {};

  String _key(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();

  Future<String> _findAlbum(String artist, String title) async {
    try {
      final uri = Uri.https('itunes.apple.com', '/search', {
        'term': '$artist $title',
        'entity': 'song',
        'media': 'music',
        'limit': '10',
      });
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return '';
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map || data['results'] is! List) return '';
      for (final item in data['results'] as List) {
        if (item is! Map) continue;
        if (_key((item['trackName'] ?? '').toString()) != _key(title) ||
            _key((item['artistName'] ?? '').toString()) != _key(artist)) {
          continue;
        }
        final value = item['collectionName'];
        if (value is String && value.trim().isNotEmpty) return value.trim();
      }
    } catch (e) {
      debugPrint('[Orchid Artwork] Album lookup failed: $e');
    }
    return '';
  }

  Future<AnimatedArtwork?> fetch({
    required String artist,
    String? album,
    String? title,
  }) async {
    if (artist.trim().isEmpty) return null;
    var resolvedAlbum = album?.trim() ?? '';
    if (resolvedAlbum.isEmpty && title?.trim().isNotEmpty == true) {
      resolvedAlbum = await _findAlbum(artist, title!);
    }
    if (resolvedAlbum.isEmpty) return null;
    final key = (artist.trim().toLowerCase(), resolvedAlbum.toLowerCase());
    if (_cache.containsKey(key)) return _cache[key];

    try {
      final uri = Uri.https('artwork.m8tec.top', '/api/v1/artwork/search', {
        'artist': artist,
        'album': resolvedAlbum,
        if (title != null && title.trim().isNotEmpty) 'title': title,
      });
      final response = await _client.get(
        uri,
        headers: const {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 9));
      if (response.statusCode == 404) {
        return null;
      }
      if (response.statusCode != 200) {
        debugPrint('[Orchid Artwork] HTTP ${response.statusCode}');
        return null;
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map) return null;
      final result = Map<String, dynamic>.from(decoded);
      final resultArtist = (result['artist'] ?? '').toString();
      if (resultArtist.isNotEmpty && _key(resultArtist) != _key(artist)) {
        debugPrint('[Orchid Artwork] Skipping artwork for a different artist');
        return null;
      }
      final portraitUrl = result['url_tall'];
      final squareUrl = result['url'];
      // HLS streams returned by the API are played directly with media_kit.
      String? valid(Object? candidate) {
        if (candidate is! String || candidate.isEmpty) return null;
        final parsed = Uri.tryParse(candidate);
        if (parsed == null ||
            parsed.scheme != 'https' ||
            parsed.host.isEmpty ||
            !parsed.path.toLowerCase().endsWith('.m3u8')) {
          return null;
        }
        return candidate;
      }

      final portrait = valid(portraitUrl);
      final square = valid(squareUrl);
      if (portrait != null || square != null) {
        return _cache[key] =
            AnimatedArtwork(square: square, portrait: portrait);
      }
    } catch (e) {
      debugPrint('[Orchid Artwork] Lookup failed: $e');
    }
    return null;
  }
}
