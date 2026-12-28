import 'downloads.dart';
import 'apple_artwork_service.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:io' show HttpDate, HttpException;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'lyrics_service.dart';
import 'orchid_account.dart';

import '../models/addon.dart';
import 'same_song.dart';
import 'search_ranker.dart';
import 'playback_failure.dart';
import 'youtube_link.dart';

class AddonService {
  final Downloads downloads;
  static const _itunesSearch = 'https://itunes.apple.com/search';

  final http.Client _client;
  final DateTime Function() _now;
  final _cooldowns = <String, DateTime>{};
  final _pendingStreams = <(String, String), Future<StreamInfo>>{};
  final _pendingSearches = <(String, String), Future<List<Map<String, dynamic>>>>{};
  final _recentSearches = <(String, String), (DateTime, List<Map<String, dynamic>>)>{};
  OrchidAccount? _account;
  bool get online => _account?.signedIn ?? true;
  int _revision = 0;
  int _searchEpoch = 0;
  void configure(OrchidAccount account) => _account = account;
  void reset() {
    _revision = 0;
    // Search results may depend on the account's private add-on configuration.
    _searchEpoch++;
    _recentSearches.clear();
    _pendingSearches.clear();
    _pendingStreams.clear();
  }

  /// Last resolve steps for UI (newest last).
  final List<String> lastDebug = [];

  AddonService({http.Client? client, DateTime Function()? now, Downloads? downloads})
      : downloads = downloads ?? Downloads(artworkLookup: (song) =>
          AppleArtworkService.instance.trackOrAlbum(artist: song.artist,
            title: song.title, album: song.album)),
        _client = client ?? http.Client(), _now = now ?? DateTime.now;

  void _log(String msg) {
    debugPrint('[Orchid] $msg');
    lastDebug.add(msg);
    if (lastDebug.length > 40) {
      lastDebug.removeRange(0, lastDebug.length - 40);
    }
  }

  static String normalizeBase(String url) {
    var u = url.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    if (u.endsWith('/manifest.json')) {
      u = u.substring(0, u.length - '/manifest.json'.length);
    }
    return u;
  }

  Future<List<InstalledAddon>> load() async {
    final account = _account;
    if (account == null || !account.signedIn) return [];
    final response = await account.loadInstalledAddons();
    _revision = (response['revision'] as num?)?.toInt() ?? 0;
    final raw = response['addons'];
    if (raw is! List) return [];
    return raw.whereType<Map>().map((entry) =>
      InstalledAddon.fromJson(Map<String,dynamic>.from(entry))
    ).toList();
  }

  Future<void> save(List<InstalledAddon> addons) async {
    final account = _account;
    if (account == null || !account.signedIn) {
      throw StateError('Sign in before changing addons');
    }
    final response = await account.saveInstalledAddons(
      addons.map((a) => a.toJson()).toList(), _revision);
    _revision = (response['revision'] as num?)?.toInt() ?? _revision + 1;
  }

  Future<InstalledAddon> fetchAndBuild(String url) async {
    final base = normalizeBase(url);
    final manifestUri = Uri.parse('$base/manifest.json');
    _log('fetch add-on manifest');
    final res =
        await _client.get(manifestUri).timeout(const Duration(seconds: 12));
    _log('manifest HTTP ${res.statusCode}');
    if (res.statusCode != 200) {
      throw Exception('manifest HTTP ${res.statusCode}');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final manifest = AddonManifest.fromJson(json);
    if (manifest.id.isEmpty || manifest.name.isEmpty) {
      throw Exception('Invalid manifest (missing id/name)');
    }
    _log(
      'installed ${manifest.name} id=${manifest.id} resources=${manifest.resources}',
    );
    return InstalledAddon(baseUrl: base, manifest: manifest);
  }

  Future<List<TrackResult>> search(
    List<InstalledAddon> addons,
    String query,
  ) async {
    final q = query.trim();
    if (q.isEmpty) return [];

    lastDebug.clear();
    _log('search q="$q" addons=${addons.length}');
    for (final a in addons) {
      _log(
        '  addon ${a.manifest.name} search=${a.manifest.canSearch} stream=${a.manifest.canStream}',
      );
    }

    final buckets = await Future.wait([
      _searchItunes(q),
      _searchAddons(addons, q),
    ]);

    final merged = [
      ...buckets[0],  // iTunes results
      ...buckets[1],  // User addon results
    ];
    _log('raw hits: itunes=${buckets[0].length} addons=${buckets[1].length}');
    final deduped = _dedupe(merged);
    _log('after dedupe: ${deduped.length}');
    return SearchRanker.rank(q, deduped);
  }

  /// Songs from one add-on alone. Unlike the combined search, this throws when
  /// the add-on fails, since there is nothing else to show.
  Future<List<TrackResult>> searchOneAddon(
      InstalledAddon addon, String query) async {
    final rows = await _addonSearch(addon.baseUrl, query)
        .timeout(const Duration(seconds: 15));
    return SearchRanker.rank(query, _dedupe([
      for (final row in rows)
        TrackResult.fromAddonJson(row, addonBaseUrl: addon.baseUrl,
            addonName: addon.manifest.name, canStream: addon.manifest.canStream),
    ]));
  }

  /// Supplement the main catalog without letting slow add-ons block its UI.
  Future<List<TrackResult>> searchCatalogSongs(
    String query,
    List<InstalledAddon> addons,
    List<TrackResult> catalog, {
    void Function(String)? onRateLimited,
  }) async {
    final addonResults = _searchAddons(addons, query,
      timeout: const Duration(seconds: 5), onRateLimited: onRateLimited);
    final phrase = SearchRanker.normalize(query);
    final shouldCheckLyrics = phrase.split(' ').length >= 4 &&
        !catalog.any((track) => SearchRanker.hasDirectMatch(query, track));
    final publicResults = catalog.isEmpty || shouldCheckLyrics
        ? await _searchItunes(query)
            .timeout(const Duration(seconds: 3), onTimeout: () => [])
        : <TrackResult>[];
    final added = await addonResults;
    final ranked = SearchRanker.rank(
      query, _dedupe([...catalog, ...publicResults, ...added]),
    );
    if (!shouldCheckLyrics || publicResults.isEmpty ||
        ranked.any((track) => SearchRanker.hasDirectMatch(query, track))) {
      return ranked;
    }

    // The public catalog sometimes returns a lyric match with no title words
    // in common. Confirm the phrase before moving that result above title hits.
    final lyrics = LyricsService(client: _client);
    final needles = ' $phrase ';
    String identity(TrackResult t) =>
        '${SearchRanker.normalize(t.artist)}|${SearchRanker.normalize(t.title)}';
    final confirmed = await Future.wait(publicResults.take(3).map((track) async {
      try {
        final results = await lyrics.searchLyrics(title: track.title, artist: track.artist)
            .timeout(const Duration(seconds: 2));
        for (final result in results) {
          if (SearchRanker.normalize(result.title) != SearchRanker.normalize(track.title) ||
              SearchRanker.normalize(result.artist) != SearchRanker.normalize(track.artist)) {
            continue;
          }
          final text = result.lyrics.plain ?? result.lyrics.displayText;
          if (' ${SearchRanker.normalize(text)} '.contains(needles)) return identity(track);
        }
      } catch (_) {
        // Keep source search results when lyrics aren't available.
      }
      return null;
    }));
    final matches = confirmed.whereType<String>().toSet();
    return [
      for (final track in ranked) if (matches.contains(identity(track))) track,
      for (final track in ranked) if (!matches.contains(identity(track))) track,
    ];
  }

  Future<List<TrackResult>> _searchItunes(String q) async {
    try {
      final uri = Uri.parse(_itunesSearch).replace(queryParameters: {
        'term': q,
        'entity': 'song',
        'media': 'music',
        'limit': '25',
      });
      final res = await _getWithRetry(uri);
      _log('itunes search HTTP ${res.statusCode}');
      if (res.statusCode != 200) return [];
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final results = body['results'] as List? ?? [];
      final out = <TrackResult>[];
      for (final item in results) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        if (m['wrapperType'] != 'track' || m['kind'] != 'song') continue;
        final art = m['artworkUrl100'] as String?;
        // Extract Spotify track ID if available in iTunes response
        String? spotifyTrackId;
        final hasSpotifyUrl = m.containsKey('spotifyUrl') || m.containsKey('spotifyURL');
        if (hasSpotifyUrl) {
          final spotifyUrl = m['spotifyUrl'] as String? ?? m['spotifyURL'] as String? ?? '';
          // Extract track ID from Spotify URL: https://open.spotify.com/track/{ID}...
          final match = RegExp(r'/track/([a-zA-Z0-9_-]+)').firstMatch(spotifyUrl);
          if (match != null) {
            spotifyTrackId = match.group(1)!;
          }
        }

        out.add(
          TrackResult(
            id: '${m['trackId']}',
            title: m['trackName'] as String? ?? 'Unknown',
            artist: m['artistName'] as String? ?? 'Unknown',
            album: m['collectionName'] as String?,
            duration: m['trackTimeMillis'] is int
                ? ((m['trackTimeMillis'] as int) / 1000).round()
                : null,
            artworkUrl: art?.replaceAll('100x100bb', '600x600bb'),
            format: 'm4a',
            previewUrl: m['previewUrl'] as String?,
            spotifyTrackId: spotifyTrackId,
            sourceId: 'itunes',
            sourceName: 'iTunes',
            fromStreamAddon: false,
          ),
        );
      }
      return out;
    } catch (e) {
      _log('itunes search error: $e');
      return [];
    }
  }

  Future<List<TrackResult>> _searchAddons(
    List<InstalledAddon> addons,
    String q, {
    Duration timeout = const Duration(seconds: 15),
    void Function(String)? onRateLimited,
  }) async {
    final searchable = addons.where((a) => a.manifest.canSearch).toList();
    _log('searchable addons: ${searchable.length}');
    final results = <TrackResult>[];

    await Future.wait(searchable.map((addon) async {
      try {
        final tracks = await _addonSearch(addon.baseUrl, q).timeout(timeout);
        _log('${addon.manifest.name} tracks=${tracks.length}');
        for (final t in tracks) {
          results.add(
            TrackResult.fromAddonJson(
              t,
              addonBaseUrl: addon.baseUrl,
              addonName: addon.manifest.name,
              canStream: addon.manifest.canStream,
            ),
          );
        }
      } on AddonRequestFailure catch (e) {
        _log('${addon.manifest.name} search HTTP ${e.status}');
        if (e.status == 429) onRateLimited?.call(addon.manifest.name);
      } catch (e) {
        _log('${addon.manifest.name} search error (${e.runtimeType})');
      }
    }));

    return results;
  }

  /// Collapse duplicate recordings even when providers attach different ISRCs,
  /// IDs or albums to the same title/artist. Explicit version titles remain
  /// separate (for example: live, acoustic or remastered).
  List<TrackResult> _dedupe(List<TrackResult> input) {
    int priority(TrackResult t) {
      if (t.fromStreamAddon) return 0;
      if (t.spotifyTrackId?.isNotEmpty ?? false) return 1;
      if (t.previewUrl?.isNotEmpty ?? false) return 2;
      return 3;
    }

    // List.sort may reorder equals, so put each group in place by hand.
    final ranked = [
      for (var level = 0; level < 4; level++)
        ...input.where((track) => priority(track) == level),
    ];

    final songs = <String, List<SongIdentity>>{};
    final ids = <String>{};
    final result = <TrackResult>[];
    for (final track in ranked) {
      // Do not use ISRC as the primary key: the same song can have several
      // ISRCs, while many other hits have no ISRC at all.
      final song = SongIdentity(track);
      final group = songs.putIfAbsent(song.base, () => []);
      final listed = track.id.isNotEmpty &&
          !ids.add('${track.sourceId}|${track.id}');
      if (listed || group.any(song.matches)) {
        continue;
      }
      group.add(song);
      result.add(track);
    }
    _log('collapsed ${input.length - result.length} duplicate songs');
    return result;
  }

  Future<StreamInfo> resolvePlayback(
    TrackResult track,
    List<InstalledAddon> addons,
  ) async {
    final local = await downloads.lookup(track);
    if (local != null) return local;
    if (track.sourceId == 'orchid-download') {
      throw const PlaybackFailure('This download is no longer available.');
    }
    lastDebug.clear();
    _log(
      'resolvePlayback "${track.title}" – ${track.artist} '
      'source=${track.sourceName} fromStreamAddon=${track.fromStreamAddon} '
      'preview=${track.previewUrl != null}',
    );

    final streamAddons =
        addons.where((a) => a.manifest.canStream).toList();
    _log('stream-capable addons: ${streamAddons.length}');
    for (final a in streamAddons) {
      _log(
        '  stream addon ${a.manifest.name} search=${a.manifest.canSearch} '
        'resources=${a.manifest.resources}',
      );
    }

    if (streamAddons.isEmpty) {
      _log('no stream addons installed');
    }

    PlaybackFailure? failure;

    // 1) Track already tied to a stream addon
    if (track.fromStreamAddon &&
        track.addonBaseUrl != null &&
        track.addonBaseUrl!.isNotEmpty) {
      _log('step1: direct stream from ${track.sourceName}');
      try {
        return await _streamFromAddon(track.addonBaseUrl!, track.id, track.videoId, track.service);
      } catch (e) {
        failure = PlaybackFailure.source(track.sourceName, e);
        _log('step1 FAILED: $failure');
      }
    } else {
      _log('step1 skipped (not from stream addon)');
    }

    // 2) Match on each stream addon
    final query = '${track.artist} ${track.title}';
    _log('step2: match query="$query"');
    for (final addon in streamAddons) {
      if (track.addonBaseUrl == addon.baseUrl) {
        _log('step2 skip same addon ${addon.manifest.name}');
        continue;
      }
      _log('step2 try ${addon.manifest.name}');
      try {
        final matched = await _matchOnAddon(addon, track, query);
        if (matched == null) {
          _log('step2 ${addon.manifest.name}: no match');
          continue;
        }
        _log('step2 ${addon.manifest.name}: matched track → stream');
        return await _streamFromAddon(addon.baseUrl, matched.$1, matched.$2, matched.$3);
      } catch (e) {
        final cause = PlaybackFailure.source(addon.manifest.name, e);
        failure ??= cause;
        _log('step2 FAILED: $cause');
      }
    }

    // 3) Preview fallback
    if (track.previewUrl != null && track.previewUrl!.isNotEmpty) {
      _log('step3: falling back to preview (${track.sourceName})');
      return StreamInfo(
        url: track.previewUrl!,
        format: track.format ?? 'm4a',
        quality: 'preview',
        via: '${track.sourceName} preview',
      );
    }

    _log('step3: no preview either — giving up');
    throw failure ?? (streamAddons.isEmpty
        ? const PlaybackFailure('No streaming add-on is installed and this song has no preview. Add one in Settings → Sources.')
        : const PlaybackFailure('None of your streaming add-ons found this song, and there is no preview. Try a different version or source.'));
  }

  Future<List<Map<String, dynamic>>> _addonSearch(String base, String query) {
    final q = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    final key = (base, q.toLowerCase());
    final cached = _recentSearches[key];
    if (cached != null && _now().isBefore(cached.$1)) return Future.value(cached.$2);
    final epoch = _searchEpoch;
    return _pendingSearches.putIfAbsent(key, () async {
      try {
        final uri = Uri.parse('$base/search').replace(queryParameters: {'q': q});
        final res = await _getAddon(uri, 'search');
        if (res.statusCode != 200) throw AddonRequestFailure('search', res.statusCode);
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final tracks = (body['tracks'] as List? ?? []).whereType<Map>()
            .map((track) => Map<String, dynamic>.from(track)).toList();
        if (epoch == _searchEpoch) {
          if (_recentSearches.length >= 64) _recentSearches.remove(_recentSearches.keys.first);
          _recentSearches[key] = (_now().add(const Duration(minutes: 2)), tracks);
        }
        return tracks;
      } finally {
        if (epoch == _searchEpoch) _pendingSearches.remove(key);
      }
    });
  }

  Future<http.Response> _getAddon(Uri uri, String operation) async {
    // Share cooldowns between browse and playback requests to the same server.
    final origin = uri.origin;
    final blockedUntil = _cooldowns[origin];
    if (blockedUntil != null) {
      if (_now().isBefore(blockedUntil)) {
        throw AddonRequestFailure(operation, 429, retryAfter: blockedUntil.difference(_now()));
      }
      _cooldowns.remove(origin);
    }
    final res = await _client.get(uri).timeout(const Duration(seconds: 12));
    if (res.statusCode != 429) return res;
    final now = _now();
    final header = res.headers.entries
        .where((entry) => entry.key.toLowerCase() == 'retry-after')
        .firstOrNull?.value.trim() ?? '';
    final seconds = int.tryParse(header);
    var retryAt = now.add(const Duration(minutes: 1));
    if (seconds != null && seconds >= 0 && seconds <= 315360000) {
      retryAt = now.add(Duration(seconds: seconds == 0 ? 1 : seconds));
    } else if (header.isNotEmpty) {
      try {
        final date = HttpDate.parse(header);
        retryAt = date.isAfter(now) ? date : now.add(const Duration(seconds: 1));
      } on HttpException {
        // No usable Retry-After: let the server cool down for a minute.
      } on FormatException {
        // Also handle invalid date components.
      }
    }
    final current = _cooldowns[origin];
    if (current != null && current.isAfter(retryAt)) retryAt = current;
    _cooldowns[origin] = retryAt;
    throw AddonRequestFailure(operation, 429, retryAfter: retryAt.difference(now));
  }

  // Retry only transient transport failures, not rate limits or 'not found'.
  Future<http.Response> _getWithRetry(Uri uri) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final response = await _getAddon(uri, 'stream');
        if (![500, 502, 503, 504].contains(response.statusCode) ||
            attempt == 2) {
          return response;
        }
        _log('Temporary source HTTP ${response.statusCode}; retry ${attempt + 1}/2');
      } on AddonRequestFailure {
        rethrow;
      } catch (e) {
        if (attempt == 2) rethrow;
        _log('Temporary source error (${e.runtimeType}); retry ${attempt + 1}/2');
      }
      await Future<void>.delayed(Duration(milliseconds: 450 * (attempt + 1)));
    }
    throw StateError('Source request retry exhausted');
  }

  /// A YouTube video that an add-on lists for exactly this song.
  Future<String?> findVideo(
      TrackResult track, List<InstalledAddon> addons) async {
    if (!online) return null;
    for (final addon in addons.where((a) => a.manifest.canSearch)) {
      try {
        String? best;
        var bestScore = 4; // Title and artist must both agree.
        for (final row in await _addonSearch(
            addon.baseUrl, '${track.artist} ${track.title}')) {
          final id = row['videoId'];
          final score = _matchScore(track, row);
          if (id is String && YouTubeLink.validId(id) != null &&
              score > bestScore) {
            best = id;
            bestScore = score;
          }
        }
        if (best != null) return best;
      } catch (error) {
        _log('video lookup on ${addon.manifest.name} failed: $error');
      }
    }
    return null;
  }

  /// The add-on's ID for the best match, its YouTube video and its service.
  Future<(String, String?, String?)?> _matchOnAddon(
    InstalledAddon addon,
    TrackResult target,
    String query,
  ) async {
    if (!addon.manifest.canSearch) {
      _log(
        '  ${addon.manifest.name}: no search capability '
        '(resources=${addon.manifest.resources}) — cannot match iTunes hit',
      );
      return null;
    }

    final tracks = await _addonSearch(addon.baseUrl, query);
    _log('  candidates=${tracks.length}');

    String? bestId;
    String? bestVideo;
    String? bestService;
    var bestScore = -1;
    String? bestLabel;
    for (final m in tracks) {
      final score = _matchScore(target, m);
      final label = '${m['title']} – ${m['artist']}';
      if (score > bestScore) {
        bestScore = score;
        bestId = '${m['id']}';
        bestVideo = m['videoId'] is String ? m['videoId'] as String : null;
        bestService = musicServiceOf(m);
        bestLabel = label;
      }
    }
    _log('  best score=$bestScore id=$bestId ($bestLabel) need>=2');
    if (bestScore >= 2 && bestId != null) return (bestId, bestVideo, bestService);
    return null;
  }

  int _matchScore(TrackResult target, Map<String, dynamic> candidate) {
    var score = 0;
    final cTitle = '${candidate['title'] ?? ''}'.toLowerCase();
    final cArtist = '${candidate['artist'] ?? ''}'.toLowerCase();
    final tTitle = target.title.toLowerCase();
    final tArtist = target.artist.toLowerCase();

    if (target.isrc != null &&
        candidate['isrc'] != null &&
        '${candidate['isrc']}'.toUpperCase() == target.isrc!.toUpperCase()) {
      return 100;
    }
    if (cTitle == tTitle) {
      score += 3;
    } else if (cTitle.contains(tTitle) || tTitle.contains(cTitle)) {
      score += 2;
    }
    if (cArtist == tArtist) {
      score += 3;
    } else if (cArtist.contains(tArtist) || tArtist.contains(cArtist)) {
      score += 1;
    }
    if (target.duration != null && candidate['duration'] is int) {
      final d = ((candidate['duration'] as int) - target.duration!).abs();
      if (d <= 3) {
        score += 2;
      } else if (d <= 8) {
        score += 1;
      }
    }
    return score;
  }

  // A tap can race next-track prefetch. Share the in-flight request only;
  // signed stream URLs may expire or be single-use.
  Future<StreamInfo> _streamFromAddon(
      String baseUrl, String id, String? videoId, String? service) {
    final key = (baseUrl, id);
    final epoch = _searchEpoch;
    return _pendingStreams.putIfAbsent(key, () async {
      try {
        return await _fetchStream(baseUrl, id, videoId, service);
      } finally {
        if (epoch == _searchEpoch) _pendingStreams.remove(key);
      }
    });
  }

  Future<StreamInfo> _fetchStream(
      String baseUrl, String id, String? videoId, String? service) async {
    final uri = Uri.parse('$baseUrl/stream/${Uri.encodeComponent(id)}');
    final res = await _getWithRetry(uri);
    _log('  stream HTTP ${res.statusCode}');
    if (res.statusCode != 200) {
      throw AddonRequestFailure('stream', res.statusCode);
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final url = body['url'];
    if (url is! String || url.trim().isEmpty) {
      throw const PlaybackFailure('The add-on didn’t provide a playable audio link. Try another source.');
    }
    return StreamInfo.fromJson(body, via: baseUrl, videoId: videoId, service: service);
  }
}
