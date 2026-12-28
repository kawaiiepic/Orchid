import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'music_library.dart';

/// Playlist details read from a public Spotify link.
class SpotifyPlaylistImport {
  final String name;
  final String creator;
  final List<SavedSong> songs;
  const SpotifyPlaylistImport(this.name, this.songs, {this.creator = 'Spotify'});
}

/// Reads public playlists for import, using Spotify client credentials.
class SpotifyService {
  final http.Client _client;

  SpotifyService({http.Client? client}) : _client = client ?? http.Client();

  /// OAuth token cache key
  
  /// Access token (expires in 1 hour)
  String? _accessToken;
  DateTime? _tokenExpiry;

  /// Get access token for Spotify API
  Future<String> getAccessToken() async {
    // Check cache first
    if (_accessToken != null && _tokenExpiry != null && 
        _tokenExpiry!.isAfter(DateTime.now().add(const Duration(seconds: 60)))) {
      debugPrint('[Orchid] Spotify: Using cached token');
      return _accessToken!;
    }

    try {
      // Exchange client credentials for access token
      final authUri = Uri.parse('https://accounts.spotify.com/api/token');
      
      final authHeaders = {
        'Authorization': 'Basic ${_base64Encode('$_clientId:$_clientSecret')}'.replaceAll('\n', ''),
        'Content-Type': 'application/x-www-form-urlencoded',
      };

      final res = await _client.post(
        authUri,
        headers: authHeaders,
        body: 'grant_type=client_credentials',
      ).timeout(const Duration(seconds: 30));

      if (res.statusCode != 200) {
        debugPrint('[Orchid] Spotify: Failed to get token - ${res.statusCode}');
        throw Exception('Failed to authenticate with Spotify API');
      }

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final token = body['access_token'] as String;
      
      // Cache token (expires in 3600 seconds per Spotify docs)
      _accessToken = token;
      _tokenExpiry = DateTime.now().add(const Duration(seconds: 3500));
      
      debugPrint('[Orchid] Spotify: Got access token');
      return token;
    } catch (e) {
      debugPrint('[Orchid] Spotify: Error getting token: $e');
      rethrow;
    }
  }

  static String _base64Encode(String text) {
    return base64Encode(utf8.encode(text));
  }

  /// Import playlist metadata from a Spotify link.
  Future<SpotifyPlaylistImport> importPublicPlaylist(String link) async {
    final parsed = Uri.tryParse(link.trim());
    if (parsed == null ||
        !(parsed.host == 'open.spotify.com' ||
          parsed.host == 'www.open.spotify.com') ||
        parsed.pathSegments.length < 2 ||
        parsed.pathSegments[0] != 'playlist' ||
        !RegExp(r'^[a-zA-Z0-9]{22}$').hasMatch(parsed.pathSegments[1])) {
      throw const FormatException(
        'Enter a Spotify playlist link, for example '
        'https://open.spotify.com/playlist/...');
    }
    final id = parsed.pathSegments[1];
    final token = await getAccessToken();
    final headers = {'Authorization': 'Bearer $token', 'Accept': 'application/json'};
    Future<Map<String, dynamic>> fetch(Uri uri) async {
      final response = await _client.get(uri, headers: headers)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw StateError(
          'Spotify denied playlist access. Spotify now restricts playlist '
          'items to playlists owned by or shared with the signed-in Spotify '
          'user. Orchid needs Spotify account authorization for this link.');
      }
      if (response.statusCode != 200) {
        throw StateError('Spotify returned HTTP ${response.statusCode}.');
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) throw const FormatException('Invalid Spotify response');
      return Map<String, dynamic>.from(decoded);
    }
    final info = await fetch(Uri.parse('https://api.spotify.com/v1/playlists/$id'));
    final name = (info['name'] ?? 'Imported Spotify playlist').toString();
    final songs = <SavedSong>[];
    final seen = <String>{};
    Uri? page = Uri.parse('https://api.spotify.com/v1/playlists/$id/items?limit=50');
    while (page != null) {
      final data = await fetch(page);
      for (final entry in data['items'] is List ? data['items'] as List : const []) {
        if (entry is! Map) continue;
        final track = entry['item'] ?? entry['track'];
        if (track is! Map || track['type'] == 'episode') continue;
        final artists = track['artists'];
        final artist = artists is List && artists.isNotEmpty && artists.first is Map
            ? (artists.first['name'] ?? '').toString() : '';
        final title = (track['name'] ?? '').toString();
        if (title.isEmpty || artist.isEmpty) continue;
        final album = track['album'];
        String? artwork;
        if (album is Map && album['images'] is List &&
            (album['images'] as List).isNotEmpty &&
            (album['images'] as List).first is Map) {
          artwork = ((album['images'] as List).first as Map)['url']?.toString();
        }
        final duration = track['duration_ms'] is num
            ? ((track['duration_ms'] as num) / 1000).round() : null;
        final song = SavedSong(title, artist,
          album: album is Map ? album['name']?.toString() : null,
          artwork: artwork, duration: duration);
        if (seen.add(song.key)) songs.add(song);
      }
      final next = data['next']?.toString();
      page = next != null && next.startsWith('https://api.spotify.com/')
          ? Uri.parse(next) : null;
    }
    if (songs.isEmpty) {
      throw const FormatException('This playlist has no importable songs.');
    }
    final owner = info['owner'];
    final creator = owner is Map
        ? (owner['display_name'] ?? owner['id'] ?? 'Spotify').toString()
        : 'Spotify';
    return SpotifyPlaylistImport(name, songs, creator: creator);
  }

  /// Spotify API credentials (stored in code for now)
  static const _clientId = '3f8ea455038c4abab2e533a540d5de4c';
  static const _clientSecret = 'e0bc707c20d94c07a5ff5b7138be108f';
}