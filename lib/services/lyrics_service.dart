import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/addon.dart';

class LyricsContributor {
  final String id;
  final String username;
  final String url;
  final String? avatar;

  const LyricsContributor({
    required this.id,
    required this.username,
    required this.url,
    this.avatar,
  });

  factory LyricsContributor.fromJson(Map<String, dynamic> json) {
    return LyricsContributor(
      id: json['id'] as String? ?? '',
      username: json['username'] as String? ?? '',
      url: json['url'] as String? ?? '',
      avatar: json['avatar'] as String?,
    );
  }
}

class LyricSyllable {
  final String text;
  final double start;
  final double end;
  final bool isPartOfWord;
  final String? transliteratedText;

  const LyricSyllable({
    required this.text,
    required this.start,
    required this.end,
    this.isPartOfWord = false,
    this.transliteratedText,
  });

  factory LyricSyllable.fromJson(Map<String, dynamic> json) {
    return LyricSyllable(
      text: json['Text'] as String? ?? '',
      start: (json['StartTime'] as num?)?.toDouble() ?? 0,
      end: (json['EndTime'] as num?)?.toDouble() ?? 0,
      isPartOfWord: json['IsPartOfWord'] as bool? ?? false,
      transliteratedText: json['TransliteratedText'] as String?,
    );
  }

  bool timedAt(double t) => t >= start && t < end;
  bool activeAt(double t) => timedAt(t);
}

class LyricLine {
  final List<LyricSyllable> lead;
  final List<LyricSyllable> background;
  final double start;
  final double end;
  final bool oppositeAligned;
  final String? plainText;
  final String? translatedText;
  final bool isInterlude;
  final List<LyricSyllable> interludeDots;

  const LyricLine({
    this.lead = const [],
    this.background = const [],
    required this.start,
    required this.end,
    this.oppositeAligned = false,
    this.plainText,
    this.translatedText,
    this.isInterlude = false,
    this.interludeDots = const [],
  });

  bool get hasSyllables => lead.isNotEmpty;

  String get text {
    if (isInterlude) return '';
    if (plainText != null && plainText!.isNotEmpty) return plainText!;
    if (lead.isEmpty) return '';
    final buf = StringBuffer();
    for (var i = 0; i < lead.length; i++) {
      final s = lead[i];
      buf.write(s.text);
      final nextIsContinuation =
          i + 1 < lead.length && lead[i + 1].isPartOfWord;
      if (!s.isPartOfWord && !nextIsContinuation && i + 1 < lead.length) {
        buf.write(' ');
      }
    }
    return buf.toString().trim();
  }

  bool activeAt(double t) => t >= start && t < end;

  int activeLeadIndex(double t) {
    if (lead.isEmpty) return -1;
    if (t < lead.first.start) return -1;
    var idx = 0;
    for (var i = 0; i < lead.length; i++) {
      if (t >= lead[i].start) {
        idx = i;
      } else {
        break;
      }
    }
    return idx;
  }
}

class LyricsResult {
  final String? plain;
  final String? synced;
  final List<LyricLine> lines;
  final bool hasSync;
  final String source;
  final String? sourceVia;
  final String? bodyType;
  final String? trackId;
  final List<String> songWriters;
  final LyricsContributor? uploader;
  final LyricsContributor? maker;
  final double? startTime;
  final double? endTime;

  const LyricsResult({
    this.plain,
    this.synced,
    this.lines = const [],
    this.hasSync = false,
    this.source = 'unknown',
    this.sourceVia,
    this.bodyType,
    this.trackId,
    this.songWriters = const [],
    this.uploader,
    this.maker,
    this.startTime,
    this.endTime,
  });

  bool get hasAny =>
      (plain != null && plain!.trim().isNotEmpty) ||
      (synced != null && synced!.trim().isNotEmpty) ||
      lines.isNotEmpty;

  /// The words without their timing, for audio the timing does not belong to.
  LyricsResult get untimed => hasSync
      ? LyricsResult(
          plain: displayText,
          source: source,
          sourceVia: sourceVia,
          bodyType: 'Static',
          trackId: trackId,
          songWriters: songWriters,
          uploader: uploader,
          maker: maker,
        )
      : this;

  bool get hasSyllables =>
      bodyType == 'Syllable' && lines.any((l) => l.hasSyllables);

  bool get isCommunity => source == 'spicy_lyrics';

  String get providerLabel {
    switch (source) {
      case 'spicy_lyrics':
        return 'Spicy Lyrics';
      case 'apple_music':
        return 'Apple Music';
      case 'spotify':
        return 'Spotify';
      case 'lrclib':
        return 'LRCLIB';
      default:
        return 'Lyrics';
    }
  }

  String get displayText {
    if (lines.isNotEmpty) {
      return lines
          .where((l) => !l.isInterlude)
          .map((l) => l.text)
          .where((t) => t.isNotEmpty)
          .join('\n');
    }
    if (plain != null && plain!.trim().isNotEmpty) return plain!.trim();
    if (synced != null && synced!.trim().isNotEmpty) {
      return synced!
          .split('\n')
          .map((line) =>
              line.replaceFirst(RegExp(r'^\[\d+:\d+[.,]?\d*\]\s*'), ''))
          .where((l) => l.trim().isNotEmpty)
          .join('\n');
    }
    return '';
  }

  LyricLine? lineAt(double t) {
    final i = lineIndexAt(t);
    if (i < 0 || i >= lines.length) return null;
    return lines[i];
  }

  int lineIndexAt(double t) {
    if (lines.isEmpty) return -1;
    // A held note can overlap the next vocal. Follow its new onset instead
    // of waiting for the previous line's end (which can be seconds later).
    var latest = -1;
    for (var i = 0; i < lines.length; i++) {
      final start = lines[i].start;
      if (start <= t && (latest < 0 || start > lines[latest].start)) {
        latest = i;
      }
    }
    return latest;
  }
}

class LyricsSearchMatch {
  const LyricsSearchMatch({
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.lyrics,
  });

  final String title;
  final String artist;
  final String album;
  final int? duration;
  final LyricsResult lyrics;
}

class LyricsService {
  final http.Client _client;
  static const String apiKey =
      'sl_sk_169LGcgCR0Jd02kORnaebr1XxJm59eIjb5NpDJ7zgKM';

  static const interludeThreshold = 3.0;
  static const interludePadding = 0.55;

  /// Two masters of one recording rarely differ by more than this. A radio
  /// edit, music video or live take does, and its timing drifts from the audio.
  static const _sameCut = 3;
  static const _closeCut = 5;

  LyricsService({http.Client? client}) : _client = client ?? http.Client();

  /// Catalog length in seconds. Spotify-backed results carry milliseconds.
  static int? trackSeconds(TrackResult track) {
    final value = track.duration;
    if (value == null || value <= 0) return null;
    return value >= 20000 ? (value / 1000).round() : value;
  }

  /// Whether lyrics chosen for [track] can be trusted for [audioSeconds].
  static bool sameLength(TrackResult track, int audioSeconds) {
    final listed = trackSeconds(track);
    return listed != null && (listed - audioSeconds).abs() <= _sameCut;
  }

  /// [audioSeconds] is the length of the audio being played, which can be a
  /// different version from the one in the catalog. Lyrics are only returned
  /// with timing when they fit it. Clear [timed] for audio, such as a preview
  /// clip, whose position in the song is unknown.
  Future<LyricsResult?> fetchFor(TrackResult track, {
    int? audioSeconds,
    bool timed = true,
    ValueChanged<LyricsResult>? onSynced,
  }) async {
    final seconds = audioSeconds ?? trackSeconds(track);
    // Surface line timing immediately while the syllable provider resolves.
    // Never replace synced lines with a slower, plain-text response.
    var finished = false;
    final lrclib = _fetchLrclib(track, seconds).then((result) {
      if (!finished && timed && result != null && result.hasSync) {
        onSynced?.call(result);
      }
      return result;
    });
    try {
      final spicy = await _fetchSpicy(track, seconds)
          .timeout(const Duration(seconds: 4), onTimeout: () => null);
      if (spicy?.hasSync == true) return timed ? spicy : spicy!.untimed;
      final fallback = await lrclib;
      if (fallback?.hasSync == true) return timed ? fallback : fallback!.untimed;
      return spicy?.hasAny == true ? spicy : fallback;
    } finally {
      finished = true;
    }
  }

  Future<LyricsResult?> _fetchSpicy(TrackResult track, int? seconds) async {
    try {
      // An ID names one recording, so it is only right for audio of its length.
      final known = seconds == null || trackSeconds(track) == null ||
              sameLength(track, seconds)
          ? _spicyId(track) : null;
      if (known != null) {
        final result = await _fetchSpicyById(known);
        if (result?.hasAny == true) return result;
      }
      final found = await _searchSpicy(track, seconds, except: known);
      return found == null ? null : await _fetchSpicyById(found);
    } catch (e) {
      debugPrint('[Orchid] Spicy Lyrics lookup error: $e');
      return null;
    }
  }

  /// Spicy Lyrics accepts Spotify and Apple Music track IDs and ISRCs.
  static String? _spicyId(TrackResult track) {
    final spotify = track.spotifyTrackId ?? '';
    if (RegExp(r'^[A-Za-z0-9]{22}$').hasMatch(spotify)) return spotify;
    if ((track.sourceId == 'itunes' || track.sourceId == 'apple-music') &&
        RegExp(r'^\d+$').hasMatch(track.id)) {
      return track.id;
    }
    final isrc = (track.isrc ?? '').replaceAll('-', '').toUpperCase();
    return RegExp(r'^[A-Z0-9]{12}$').hasMatch(isrc) ? isrc : null;
  }

  static const _spicyHeaders = <String, String>{
    'User-Agent': 'Orchid/0.1 (Flutter music player)',
    'Authorization': 'Bearer $apiKey',
    'Accept': 'application/json',
  };

  static const _lrclibHeaders = <String, String>{
    'User-Agent': 'Orchid/0.1 (https://github.com/kawaiiepic/Orchid)',
    'Accept': 'application/json',
  };

  Future<List<LyricsSearchMatch>> searchLyrics({
    required String title,
    String artist = '',
  }) async {
    title = title.trim();
    artist = artist.trim();
    if (title.isEmpty) return const [];
    final uri = Uri.https('lrclib.net', '/api/search', {
      'track_name': title,
      if (artist.isNotEmpty) 'artist_name': artist,
    });
    final response = await _client.get(uri, headers: _lrclibHeaders)
        .timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) {
      throw StateError('Lyrics search returned ${response.statusCode}');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! List) throw const FormatException('Invalid lyrics search response');
    final results = <LyricsSearchMatch>[];
    for (final item in data) {
      if (item is! Map) continue;
      final row = Map<String, dynamic>.from(item);
      final title = (row['trackName'] ?? row['name'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      final lyrics = _lrclibResult(row);
      if (lyrics == null || !lyrics.hasAny) continue;
      final duration = row['duration'];
      results.add(LyricsSearchMatch(
        title: title,
        artist: (row['artistName'] ?? '').toString().trim(),
        album: (row['albumName'] ?? '').toString().trim(),
        duration: duration is num ? duration.round() : null,
        lyrics: lyrics,
      ));
    }
    return results;
  }

  Future<LyricsResult?> _fetchLrclib(TrackResult track, int? seconds) async {
    LyricsResult? words;
    try {
      // With a duration LRCLIB only answers with a version within 2 seconds.
      // Without one it can answer with a radio edit for an album track.
      final uri = Uri.https('lrclib.net', '/api/get', {
        'artist_name': track.artist,
        'track_name': track.title,
        if (track.album?.isNotEmpty == true) 'album_name': track.album!,
        if (seconds != null) 'duration': '$seconds',
      });
      final res = await _client.get(uri, headers: _lrclibHeaders)
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map) {
          final lyrics = _lrclibResult(Map<String, dynamic>.from(decoded));
          if (lyrics?.hasSync == true) return lyrics;
          if (lyrics?.hasAny == true) words = lyrics;
        }
      } else {
        debugPrint('[Orchid] LRCLIB exact HTTP ${res.statusCode}');
        if (res.statusCode == 429) return null;
      }
    } catch (e) {
      debugPrint('[Orchid] LRCLIB exact lookup error: $e');
    }

    // A metadata mismatch should not result in "Lyrics not found".
    // Search returns several candidates, which we rank before using.
    try {
      final wanted = _normalizeTitle(track.title);
      final artists = _artistNames(track.artist);
      final matches = await searchLyrics(
          title: _coreTitle(track.title), artist: track.artist);
      LyricsSearchMatch? best;
      var bestScore = double.negativeInfinity;
      var bestFits = false;
      for (final candidate in matches) {
        // Never silently substitute another song's or artist's lyrics.
        if (_normalizeTitle(candidate.title) != wanted ||
            _artistNames(candidate.artist).intersection(artists).isEmpty) {
          continue;
        }
        final length = candidate.duration;
        final gap = seconds == null || length == null
            ? null : (length - seconds).abs();
        final fits = seconds == null || (gap != null && gap <= _closeCut);
        // Usable timing comes first, then the same cut, then the same album.
        var score = candidate.lyrics.hasSync && fits ? 1000.0 : 0.0;
        if (gap != null) score -= gap <= _sameCut ? gap : math.min(gap * 10, 500);
        if (track.album != null &&
            _normalizeLyricName(candidate.album) ==
                _normalizeLyricName(track.album!)) {
          score += 4;
        }
        if (score > bestScore) {
          bestScore = score;
          best = candidate;
          bestFits = fits;
        }
      }
      if (best != null && best.lyrics.hasSync && bestFits) {
        debugPrint('[Orchid] lyrics: LRCLIB search matched');
        return best.lyrics;
      }
      // The words are still right for another cut, but its timing is not.
      return words ?? best?.lyrics.untimed;
    } catch (e) {
      debugPrint('[Orchid] LRCLIB search error: $e');
    }
    return words;
  }

  static String _normalizeLyricName(String value) {
    final plain = value
        .toLowerCase()
        .replaceAll(RegExp(r"['\u2018\u2019]"), '')
        .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')
        .trim();
    return plain.isEmpty ? value.trim().toLowerCase() : plain;
  }

  /// Drops guest and remaster notes, which providers write inconsistently.
  /// Live, acoustic and remix notes stay: those are different recordings.
  static String _coreTitle(String value) {
    final core = value
        .replaceAll(RegExp(r'\s*[(\[](?:feat\.?|ft\.?|featuring|with)\s[^)\]]*[)\]]',
            caseSensitive: false), '')
        .replaceAll(RegExp(r'\s*[(\[][^()\[\]]*\bremaster(?:ed)?\b[^()\[\]]*[)\]]',
            caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+-\s+(?:\d{4}\s+)?(?:digital(?:ly)?\s+)?remaster(?:ed)?\b.*$',
            caseSensitive: false), '')
        .trim();
    return core.isEmpty ? value : core;
  }

  static String _normalizeTitle(String value) =>
      _normalizeLyricName(_coreTitle(value));

  static Set<String> _artistNames(String value) => {
        _normalizeLyricName(value),
        for (final name in value.split(RegExp(
            r'\s*[,;&/]\s*|\s+(?:feat\.?|ft\.?|featuring|x)\s+',
            caseSensitive: false)))
          if (name.trim().isNotEmpty) _normalizeLyricName(name),
      };

  LyricsResult? _lrclibResult(Map<String, dynamic> data) {
    if (data['instrumental'] == true) return null;
    final synced = data['syncedLyrics'] is String ? data['syncedLyrics'] as String : null;
    final plain = data['plainLyrics'] is String ? data['plainLyrics'] as String : null;
    if (synced?.trim().isNotEmpty != true) {
      if (plain?.trim().isNotEmpty != true) return null;
      return LyricsResult(
        plain: plain!.trim(),
        hasSync: false,
        source: 'lrclib',
        bodyType: 'Static',
      );
    }
    final lines = _insertInterludes(_parseLrc(synced!));
    return LyricsResult(
      plain: plain?.trim(),
      synced: synced,
      lines: lines,
      hasSync: lines.isNotEmpty,
      source: 'lrclib',
      bodyType: lines.isNotEmpty ? 'Line' : 'Static',
    );
  }

  List<LyricLine> _parseLrc(String lrc) {
    final stamp = RegExp(r'\[(\d+):(\d+)(?:[.,:](\d+))?\]');
    final offset = RegExp(r'\[offset:\s*([+-]?\d+)\s*\]', caseSensitive: false)
        .firstMatch(lrc)?.group(1);
    final lead = (int.tryParse(offset ?? '') ?? 0) / 1000;
    final wordStamp = RegExp(r'<\d+:\d+(?:[.,:]\d+)?>');
    final timed = <(double, String)>[];
    for (final line in lrc.split('\n')) {
      final stamps = stamp.allMatches(line);
      if (stamps.isEmpty) continue;
      final text = line.substring(stamps.last.end)
          .replaceAll(wordStamp, '').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isEmpty) continue;
      for (final match in stamps) {
        final minutes = int.parse(match.group(1)!);
        final seconds = int.parse(match.group(2)!);
        final fraction = double.parse('0.${match.group(3) ?? '0'}');
        final t = minutes * 60 + seconds + fraction - lead;
        timed.add((math.max(0.0, t), text));
      }
    }
    timed.sort((a, b) => a.$1.compareTo(b.$1));
    final lines = <LyricLine>[];
    for (var i = 0; i < timed.length; i++) {
      final start = timed[i].$1;
      final next = i + 1 < timed.length ? timed[i + 1].$1 : start + 5;
      final end = next - start > 10 ? start + 6 : next;
      lines.add(LyricLine(
        plainText: timed[i].$2,
        start: start,
        end: math.max(end, start + 0.1),
      ));
    }
    return lines;
  }

  /// The ID of this recording, or null when no result is clearly it. Covers,
  /// live takes and edits are listed too, and their timing would not fit.
  Future<String?> _searchSpicy(TrackResult track, int? seconds,
      {String? except}) async {
    final res = await _client.get(
        Uri.https('api.spicylyrics.org', '/v1/tracks/search', {
          'title': track.title,
          'artist': track.artist,
          if (track.album?.isNotEmpty == true) 'album': track.album!,
          if (seconds != null) 'duration': '$seconds',
        }), headers: _spicyHeaders).timeout(const Duration(seconds: 5));
    if (res.statusCode != 200) return null;
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    final body = data is Map ? data['Body'] : null;
    final results = body is Map ? body['results'] : null;
    if (results is! List) return null;
    final title = _editTitle(track.title);
    for (final item in results.whereType<Map>()) {
      final id = item['id'];
      final ids = item['ids'];
      if (id is! String || id.isEmpty || id == except ||
          (except != null && ids is Map && ids.containsValue(except))) {
        continue;
      }
      final length = item['duration'];
      if (seconds != null &&
          (length is! num || (length - seconds).abs() > _sameCut)) {
        continue;
      }
      // Sources often leave "Radio Edit" out of a title. With the right
      // length, such an edit is the recording that is playing.
      if (item['tier'] == 'exact' ||
          (seconds != null && item['tier'] == 'version' &&
              _editTitle('${item['title']}') == title)) {
        return id;
      }
    }
    return null;
  }

  static String _editTitle(String value) => _normalizeTitle(value).replaceAll(
      RegExp(r' (?:radio edit|edit|(?:single|album|original) version)$'), '');

  Future<LyricsResult?> _fetchSpicyById(String id) async {
    try {
      final res = await _client.get(
          Uri.https('api.spicylyrics.org', '/v1/lyrics/$id'),
          headers: _spicyHeaders).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      if (!data.containsKey('Body')) return null;
      final bodyData = data['Body'] as Map<String, dynamic>;
      if (bodyData.containsKey('error')) return null;
      return _parseBody(bodyData);
    } catch (e) {
      debugPrint('[Orchid] lyrics fetch error: $e');
      return null;
    }
  }

  LyricsResult _parseBody(Map<String, dynamic> bodyData) {
    final type = bodyData['Type'] as String?;
    final source = bodyData['source'] as String? ?? 'unknown';
    final sourceVia = bodyData['source_via'] as String?;
    final trackId = bodyData['id'] as String?;
    final songWriters = (bodyData['SongWriters'] as List?)
            ?.map((e) => '$e')
            .toList() ??
        const <String>[];
    final startTime = (bodyData['StartTime'] as num?)?.toDouble();
    final endTime = (bodyData['EndTime'] as num?)?.toDouble();

    LyricsContributor? uploader;
    LyricsContributor? maker;
    final attr = bodyData['UploadAttribution'];
    if (attr is Map && source == 'spicy_lyrics') {
      final u = attr['Uploader'];
      if (u is Map) {
        uploader = LyricsContributor.fromJson(Map<String, dynamic>.from(u));
      }
      final m = attr['Maker'];
      if (m is Map) {
        maker = LyricsContributor.fromJson(Map<String, dynamic>.from(m));
      }
    }

    final content = bodyData['Content'];

    LyricsResult result({
      String? plain,
      String? synced,
      List<LyricLine> lines = const [],
      bool hasSync = false,
    }) {
      return LyricsResult(
        plain: plain,
        synced: synced,
        lines: lines,
        hasSync: hasSync,
        source: source,
        sourceVia: sourceVia,
        bodyType: type,
        trackId: trackId,
        songWriters: songWriters,
        uploader: uploader,
        maker: maker,
        startTime: startTime,
        endTime: endTime,
      );
    }

    if (type == 'Syllable' && content is List) {
      final lines = <LyricLine>[];
      final plainBuf = StringBuffer();
      for (final item in content) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final itemType = (map['Type'] as String?)?.toLowerCase();
        if (itemType == 'interlude') continue;
        if (itemType != null && itemType != 'vocal') continue;

        final lead = _parseSyllableGroup(map['Lead']);
        final bg = _parseSyllableGroupList(map['Background']);
        if (lead.isEmpty && bg.isEmpty) continue;
        final leadMap = map['Lead'] is Map
            ? Map<String, dynamic>.from(map['Lead'] as Map)
            : null;
        final start = (leadMap?['StartTime'] as num?)?.toDouble() ??
            (lead.isNotEmpty ? lead.first.start : 0.0);
        final end = (leadMap?['EndTime'] as num?)?.toDouble() ??
            (lead.isNotEmpty ? lead.last.end : start);

        final line = LyricLine(
          lead: lead,
          background: bg,
          start: start,
          end: end,
          oppositeAligned: map['OppositeAligned'] as bool? ?? false,
          translatedText: leadMap?['TranslatedText'] as String?,
        );
        lines.add(line);
        final t = line.text;
        if (t.isNotEmpty) {
          if (plainBuf.isNotEmpty) plainBuf.writeln();
          plainBuf.write(t);
        }
      }
      final withInterludes = _insertInterludes(lines);
      final plain = plainBuf.toString().trim();
      return result(
        plain: plain.isEmpty ? null : plain,
        synced: _linesToRoughLrc(lines),
        lines: withInterludes,
        hasSync: withInterludes.isNotEmpty,
      );
    }

    if (type == 'Line' && content is List) {
      final lines = <LyricLine>[];
      final plainBuf = StringBuffer();
      for (final item in content) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        if ((map['Type'] as String?)?.toLowerCase() == 'interlude') continue;
        final text = map['Text'] as String? ?? '';
        if (text.isEmpty) continue;
        final start = (map['StartTime'] as num?)?.toDouble() ?? 0;
        final end = (map['EndTime'] as num?)?.toDouble() ?? start + 2;
        lines.add(LyricLine(
          plainText: text,
          start: start,
          end: end,
          oppositeAligned: map['OppositeAligned'] as bool? ?? false,
          translatedText: map['TranslatedText'] as String?,
        ));
        if (plainBuf.isNotEmpty) plainBuf.writeln();
        plainBuf.write(text);
      }
      final withInterludes = _insertInterludes(lines);
      final plain = plainBuf.toString().trim();
      return result(
        plain: plain.isEmpty ? null : plain,
        synced: _linesToRoughLrc(lines),
        lines: withInterludes,
        hasSync: withInterludes.isNotEmpty,
      );
    }

    if (type == 'Static') {
      String plain = '';
      if (content is List) {
        plain = content.map((e) {
          if (e is Map) return e['Text'] as String? ?? '';
          return '$e';
        }).where((s) => s.isNotEmpty).join('\n');
      } else if (content is String) {
        plain = content;
      }
      return result(plain: plain.trim().isEmpty ? null : plain.trim());
    }

    if (content is List) {
      final lines = <LyricLine>[];
      final plainBuf = StringBuffer();
      for (final item in content) {
        if (item is Map) {
          final text = item['Text'] as String? ?? '';
          final start = (item['StartTime'] as num?)?.toDouble();
          final end = (item['EndTime'] as num?)?.toDouble() ?? start;
          if (text.isEmpty) continue;
          if (plainBuf.isNotEmpty) plainBuf.writeln();
          plainBuf.write(text);
          if (start != null) {
            lines.add(LyricLine(
              plainText: text,
              start: start,
              end: end ?? start + 2,
            ));
          }
        }
      }
      final plain = plainBuf.toString().trim();
      final withInterludes = _insertInterludes(lines);
      return result(
        plain: plain.isEmpty ? null : plain,
        lines: withInterludes,
        hasSync: withInterludes.isNotEmpty,
      );
    }

    if (content is String && content.trim().isNotEmpty) {
      return result(plain: content.trim());
    }

    return result();
  }

  List<LyricLine> _insertInterludes(List<LyricLine> source) {
    if (source.isEmpty) return source;
    final result = <LyricLine>[];
    var latestEnd = 0.0;

    if (source.first.start >= interludeThreshold) {
      result.add(_makeInterlude(0, source.first.start));
    }

    for (var i = 0; i < source.length; i++) {
      final line = source[i];
      result.add(line);
      latestEnd = math.max(latestEnd, line.end);
      for (final s in line.lead) {
        latestEnd = math.max(latestEnd, s.end);
      }
      for (final s in line.background) {
        latestEnd = math.max(latestEnd, s.end);
      }
      if (i + 1 < source.length) {
        final next = source[i + 1];
        if (next.start - latestEnd >= interludeThreshold) {
          result.add(_makeInterlude(latestEnd, next.start));
        }
      }
    }
    return result;
  }

  LyricLine _makeInterlude(double start, double end) {
    return LyricLine(
      start: start,
      end: end,
      isInterlude: true,
      interludeDots: _interludeDots(start, end),
    );
  }

  List<LyricSyllable> _interludeDots(double start, double end) {
    final total = end - start;
    final third = total / 3;
    final padding = interludePadding / 3;
    final dot1 = math.max(start, start + third - padding);
    final dot2 = math.max(dot1, start + third * 2 - padding * 2);
    final dot3 = math.max(dot2, start + total - interludePadding);
    return [
      LyricSyllable(text: '•', start: start, end: dot1),
      LyricSyllable(text: '•', start: dot1, end: dot2),
      LyricSyllable(text: '•', start: dot2, end: dot3),
    ];
  }

  List<LyricSyllable> _parseSyllableGroup(dynamic group) {
    if (group is! Map) return const [];
    final syllables = group['Syllables'];
    if (syllables is! List) return const [];
    return syllables
        .whereType<Map>()
        .map((m) => LyricSyllable.fromJson(Map<String, dynamic>.from(m)))
        .where((s) => s.text.isNotEmpty)
        .toList();
  }

  List<LyricSyllable> _parseSyllableGroupList(dynamic bg) {
    if (bg is! List) return const [];
    final out = <LyricSyllable>[];
    for (final item in bg) {
      if (item is Map) out.addAll(_parseSyllableGroup(item));
    }
    return out;
  }

  String? _linesToRoughLrc(List<LyricLine> lines) {
    if (lines.isEmpty) return null;
    final buf = StringBuffer();
    for (final line in lines) {
      if (line.isInterlude) continue;
      final t = line.text;
      if (t.isEmpty) continue;
      buf.writeln('[${_formatLrc(line.start)}] $t');
    }
    final s = buf.toString().trim();
    return s.isEmpty ? null : s;
  }

  String _formatLrc(double seconds) {
    final totalMs = (seconds * 1000).round();
    final min = totalMs ~/ 60000;
    final sec = (totalMs % 60000) ~/ 1000;
    final ms = totalMs % 1000;
    return '$min:${sec.toString().padLeft(2, '0')}.${ms.toString().padLeft(3, '0')}';
  }


}
