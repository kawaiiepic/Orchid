import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/addon.dart';
import 'player_service.dart';
import 'youtube_link.dart';

/// Which YouTube video stands in for a song's cover, and whether it should.
class SongVideos extends ChangeNotifier {
  SongVideos._();
  static final instance = SongVideos._();

  static const _enabledKey = 'orchid_video_cover_enabled';
  static const _chosenKey = 'orchid_video_cover_choices';
  static const _limit = 300;

  bool enabled = false;
  Map<String, String> _chosen = {};
  Future<void>? _loading;

  /// Videos that YouTube would not play here, such as ones a label blocks.
  final _failed = <String>{};

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled = prefs.getBool(_enabledKey) ?? false;
      final saved = jsonDecode(prefs.getString(_chosenKey) ?? '{}');
      _chosen = {
        for (final entry in (saved as Map).entries)
          if (YouTubeLink.validId('${entry.value}') != null)
            '${entry.key}': '${entry.value}',
      };
    } catch (_) {
      _chosen = {};
    }
  }

  Future<void> setEnabled(bool value) async {
    enabled = value;
    try {
      await (await SharedPreferences.getInstance()).setBool(_enabledKey, value);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> choose(TrackResult track, String id) async {
    await load();
    _failed.remove(id);
    _chosen
      ..remove(track.dedupeKey)
      ..[track.dedupeKey] = id;
    while (_chosen.length > _limit) {
      _chosen.remove(_chosen.keys.first);
    }
    try {
      await (await SharedPreferences.getInstance())
          .setString(_chosenKey, jsonEncode(_chosen));
    } catch (_) {}
  }

  void reportFailure(String id) => _failed.add(id);

  /// The listener's own choice, else a video that the song or an add-on names.
  Future<String?> find(TrackResult track, PlayerService player) async {
    await load();
    for (final id in [
      _chosen[track.dedupeKey],
      YouTubeLink.idFor(track, videoId: player.videoIdFor(track)),
    ]) {
      if (id != null && !_failed.contains(id)) return id;
    }
    final found = await player.findVideo(track);
    return _failed.contains(found) ? null : found;
  }
}
