import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'music_library.dart';

typedef HomePick = ({SavedSong song, String reason});

/// The same identity is used for listening history, mix duplicates and hides.
String pickKey(SavedSong song) => '${_norm(song.artist)}|${_norm(song.title)}';

String _norm(String text) =>
    text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

List<SavedSong> homeSongs(Object? rows) {
  if (rows is! List) return [];
  return [
    for (final row in rows.whereType<Map>())
      if (row['title'] is String &&
          row['artist'] is String &&
          row['title'].trim().isNotEmpty &&
          row['artist'].trim().isNotEmpty)
        SavedSong(row['title'].trim(), row['artist'].trim(),
            album: row['album']?.toString(),
            artwork: (row['image'] ?? row['artwork'])?.toString(),
            duration: int.tryParse('${row['duration']}')),
  ];
}

/// A short-lived snapshot of the listener's taste. The history endpoint is
/// newest first. Replays count, but one artist cannot dominate all positions.
class HomeRecommendations {
  final _scores = <String, double>{};
  final _artists = <String, String>{};
  final _favoriteArtists = <String>{};
  final _recentArtists = <String>{};
  final _heard = <String>{};
  final _saved = <String, SavedSong>{};

  HomeRecommendations(MusicLibrary library, Map<String, dynamic>? home) {
    void boost(String name, double amount) {
      final artist = _norm(name);
      if (artist.isEmpty) return;
      _artists[artist] = name.trim();
      _scores[artist] = (_scores[artist] ?? 0) + amount;
    }

    for (final name in library.savedArtists.keys) {
      boost(name, 6);
      _favoriteArtists.add(_norm(name));
    }
    for (final song in library.favorites) {
      boost(song.artist, 5);
      _favoriteArtists.add(_norm(song.artist));
    }
    for (final song in library.favorites.followedBy(library.librarySongs)) {
      _saved[pickKey(song)] = song;
    }
    final top = home?['artists'];
    if (top is List) {
      for (final row in top.whereType<Map>().take(20)) {
        final plays = int.tryParse('${row['plays']}') ?? 0;
        boost(row['name']?.toString() ?? '', math.log(1 + math.max(0, plays)));
      }
    }
    final history = homeSongs(home?['recent']);
    final fromServer = history.map(pickKey).toSet();
    final recent = library.recentlyPlayed
        .where((song) => !fromServer.contains(pickKey(song)))
        .followedBy(history);
    var position = 0;
    for (final song in recent.take(120)) {
      _heard.add(pickKey(song));
      _recentArtists.add(_norm(song.artist));
      boost(song.artist, 5 / (1 + position++ / 6));
    }
  }

  Iterable<String> get seeds {
    final sorted = _scores.keys.toList()
      ..sort((a, b) => _scores[b]!.compareTo(_scores[a]!));
    return sorted
        .where((key) => key.length >= 2)
        .take(2)
        .map((key) => _artists[key]!);
  }

  List<HomePick> rank({
    required Iterable<SavedSong> charts,
    required Iterable<SavedSong> mixes,
    required Iterable<SavedSong> catalog,
    required Set<String> hidden,
    int limit = 12,
  }) {
    final candidates = <String, ({HomePick pick, double score, int order})>{};
    void add(SavedSong song, double base, String reason) {
      final key = pickKey(song);
      if (song.title.trim().isEmpty ||
          song.artist.trim().isEmpty ||
          hidden.contains(key) ||
          _heard.contains(key)) {
        return;
      }
      final artist = _norm(song.artist);
      final affinity = _scores[artist] ?? 0;
      final saved = _saved.containsKey(key);
      final score = saved ? -10.0 : base + math.min(12.0, affinity);
      if (candidates.containsKey(key) && candidates[key]!.score >= score) {
        return;
      }
      if (saved) {
        reason = 'Rediscover from your library';
      } else if (_favoriteArtists.contains(artist)) {
        reason = 'From a favorite artist';
      } else if (_recentArtists.contains(artist)) {
        reason = 'Based on recent listening';
      } else if (affinity > 0) {
        reason = 'From a top artist';
      }
      candidates[key] = (
        pick: (song: song, reason: reason),
        score: score,
        order: candidates.length
      );
    }

    for (final song in mixes) {
      add(song, 4, 'From your Daily Mixes');
    }
    for (final song in catalog) {
      add(song, 3, 'More by this artist');
    }
    for (final song in charts) {
      add(song, 1, 'On the charts');
    }
    for (final song in _saved.values) {
      if (candidates.length >= limit * 4) break;
      add(song, -10, 'Rediscover from your library');
    }

    final ranked = candidates.values.toList()
      ..sort((a, b) {
        final difference = b.score.compareTo(a.score);
        return difference != 0 ? difference : a.order.compareTo(b.order);
      });
    final result = <HomePick>[];
    final counts = <String, int>{};
    // Prefer different artists first. Allow one repeat to fill sparse shelves.
    for (final pass in [1, 2]) {
      for (final entry in ranked) {
        if (result.length >= limit) return result;
        final artist = _norm(entry.pick.song.artist);
        if ((counts[artist] ?? 0) >= pass || result.contains(entry.pick)) {
          continue;
        }
        counts[artist] = pass;
        result.add(entry.pick);
      }
    }
    return result;
  }
}

class HiddenPicks {
  final String _key;
  HiddenPicks(String account)
      : _key = 'orchid_hidden_picks_v1_${sha256.convert(utf8.encode(account))}';

  Future<Set<String>> load() async =>
      (await SharedPreferences.getInstance()).getStringList(_key)?.toSet() ??
      {};

  Future<void> save(Set<String> hidden) async {
    final snapshot = hidden.toList();
    final prefs = await SharedPreferences.getInstance();
    if (snapshot.isEmpty) {
      await prefs.remove(_key);
    } else {
      await prefs.setStringList(_key, snapshot);
    }
  }
}
