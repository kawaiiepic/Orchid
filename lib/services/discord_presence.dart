import 'dart:async';

import 'package:characters/characters.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/addon.dart';
import 'discord_ipc.dart';
import 'orchid_audio_player.dart';
import 'player_service.dart';

/// Shares the current title and artist with the local Discord desktop client.
/// No credentials, media URLs, or account information are sent.
class OrchidDiscordPresence extends ChangeNotifier {
  OrchidDiscordPresence(this._player) {
    if (!supported) return;
    _player.addListener(_requestSync);
    unawaited(_restore());
  }

  static const _appIdDefault =
      String.fromEnvironment('ORCHID_DISCORD_APPLICATION_ID');
  static const _idKey = 'discord.applicationId';
  static const _enabledKey = 'discord.enabled';
  static const _timeout = Duration(seconds: 3);
  static bool get supported => !kIsWeb && DiscordIpc.isAvailable;
  static bool validApplicationId(String value) =>
      RegExp(r'^\d{17,20}$').hasMatch(value);

  final PlayerService _player;
  bool _enabled = false, _loaded = false, _disposed = false;
  bool _working = false, _pending = false;
  bool get enabled => _enabled;
  bool get loaded => _loaded;
  String _id = _appIdDefault;
  String get applicationId => _id;
  String? _connectedId;
  DateTime _retryAfter = DateTime.fromMillisecondsSinceEpoch(0);
  DiscordIpc? _rpc;
  Timer? _poll;
  (String, String, int?)? _lastPresence;

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      _id = prefs.getString(_idKey) ?? _appIdDefault;
      _enabled = prefs.getBool(_enabledKey) ?? false;
    } catch (_) {
      // Presence stays opt-in if settings could not be read.
    }
    if (_disposed) return;
    _loaded = true;
    _changed();
  }

  Future<void> configure(
      {required bool enabled, required String applicationId}) async {
    if (_disposed || !_loaded || !supported) return;
    final id = applicationId.trim();
    if ((enabled || id.isNotEmpty) && !validApplicationId(id)) {
      throw const FormatException(
          'Enter a Discord Application ID (17–20 digits).');
    }
    _id = id;
    _enabled = enabled;
    _retryAfter = DateTime.fromMillisecondsSinceEpoch(0);
    _changed();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_idKey, id);
    await prefs.setBool(_enabledKey, enabled);
  }

  void _changed() {
    _poll?.cancel();
    if (_enabled && validApplicationId(_id)) {
      // Also refresh a seek or reconnect if Discord was opened after Orchid.
      _poll =
          Timer.periodic(const Duration(seconds: 15), (_) => _requestSync());
    }
    notifyListeners();
    _requestSync();
  }

  void _requestSync() {
    if (_disposed || (!_enabled && _rpc == null)) return;
    _pending = true;
    if (!_working) unawaited(_drain());
  }

  Future<void> _drain() async {
    _working = true;
    try {
      while (_pending && !_disposed) {
        _pending = false;
        await _sync();
      }
    } finally {
      _working = false;
    }
  }

  TrackResult? get _playingTrack => _enabled &&
          !_disposed &&
          _player.player.playing &&
          _player.player.processingState == OrchidProcessingState.ready
      ? _player.current
      : null;

  Future<void> _sync() async {
    try {
      if (!_enabled || (_rpc != null && _connectedId != _id)) {
        await _disconnect();
      }
      var track = _playingTrack;
      if (track == null) {
        if (_lastPresence != null && _rpc?.isConnected == true) {
          await _rpc!.setActivity(null);
        }
        _lastPresence = null;
        return;
      }
      if (!validApplicationId(_id)) return;
      if (_rpc?.isConnected != true) {
        if (DateTime.now().isBefore(_retryAfter)) return;
        await _disconnect();
        if (_playingTrack == null) return;
        final id = _id;
        final rpc = _rpc = DiscordIpc();
        _connectedId = id;
        await rpc.initialize(id).timeout(_timeout);
        track = _playingTrack;
        if (track == null || !identical(_rpc, rpc) || id != _id) return;
      }
      final title = track.title.trim().characters.take(128).toString();
      final artist = track.artist.trim().characters.take(128).toString();
      final duration = _player.player.duration?.inSeconds ?? track.duration;
      final position = _player.player.position.inSeconds;
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final end = duration != null && duration > position
          ? now + duration - position
          : null;
      final previous = _lastPresence;
      if (previous != null &&
          previous.$1 == title &&
          previous.$2 == artist &&
          (previous.$3 == end ||
              (previous.$3 != null &&
                  end != null &&
                  (previous.$3! - end).abs() < 3))) {
        return;
      }
      await _rpc!.setActivity({
        'type': 2, // Listening
        'status_display_type': 1, // Use the title in the status line.
        'details': title.isEmpty ? 'Listening to music' : title,
        if (artist.isNotEmpty) 'state': artist,
        if (end != null) 'timestamps': {'start': now - position, 'end': end},
      });
      _lastPresence = (title, artist, end);
    } catch (_) {
      // No Discord client, unavailable IPC, or a rejected presence is nonfatal.
      _retryAfter = DateTime.now().add(const Duration(seconds: 15));
      await _disconnect();
    }
  }

  Future<void> _disconnect() async {
    final rpc = _rpc;
    _rpc = null;
    _connectedId = null;
    _lastPresence = null;
    if (rpc == null) return;
    try {
      if (rpc.isConnected) await rpc.setActivity(null);
    } catch (_) {
    } finally {
      rpc.dispose();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    _player.removeListener(_requestSync);
    unawaited(_disconnect());
    super.dispose();
  }
}
