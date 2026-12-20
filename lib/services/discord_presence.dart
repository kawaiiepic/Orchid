import 'dart:async';

import 'package:characters/characters.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/addon.dart';
import 'discord_ipc.dart';
import 'orchid_audio_player.dart';
import 'player_service.dart';

/// Shares song metadata and public cover artwork with the local Discord client.
/// No credentials, media URLs, or account information are sent.
class OrchidDiscordPresence extends ChangeNotifier {
  OrchidDiscordPresence(this._player, {DiscordIpc Function()? createIpc})
      : _createIpc = createIpc ?? (() => DiscordIpc()) {
    if (!supported) return;
    _player.addListener(_requestSync);
    unawaited(_restore());
  }

  // Public Discord application identifier shared by all Orchid builds.
  static const applicationId = '1581892395505680406';
  static const _enabledKey = 'discord.enabled';
  static const _timeout = Duration(seconds: 3);
  static bool get supported => !kIsWeb && DiscordIpc.isAvailable;

  final PlayerService _player;
  final DiscordIpc Function() _createIpc;
  String? _problem;
  String get status {
    if (!_loaded) return 'Loading Discord settings…';
    if (!_enabled) {
      return 'Off. Enable to share the song, artist, album and cover with Discord.';
    }
    if (_problem != null) return _problem!;
    if (_rpc?.isConnected != true) return 'Connecting to Discord…';
    if (_lastPresence == null) return 'Connected. Play a song to share it.';
    return 'Activity sent. Enable activity sharing in Discord to make it visible.';
  }

  bool _enabled = false, _loaded = false, _disposed = false;
  bool _working = false, _pending = false;
  bool get enabled => _enabled;
  bool get loaded => _loaded;
  DateTime _retryAfter = DateTime.fromMillisecondsSinceEpoch(0);
  DiscordIpc? _rpc;
  Timer? _poll;
  (String, String, int?, String?, String)? _lastPresence;

  // Add-ons may supply private or signed URLs. Only share public catalog art.
  static String? _coverUrl(String? raw) {
    final uri = Uri.tryParse(raw?.trim() ?? '');
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.hasPort ||
        uri.path.isEmpty) {
      return null;
    }
    const catalogs = [
      'mzstatic.com',
      'scdn.co',
      'dzcdn.net',
      'last.fm',
      'lastfm.freetls.fastly.net',
      'ytimg.com',
      'ggpht.com',
      'tidal.com'
    ];
    if (!catalogs
        .any((host) => uri.host == host || uri.host.endsWith('.$host'))) {
      return null;
    }
    return uri.toString();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      _enabled = prefs.getBool(_enabledKey) ?? false;
    } catch (_) {
      // Presence stays opt-in if settings could not be read.
    }
    if (_disposed) return;
    _loaded = true;
    _changed();
  }

  Future<void> setEnabled(bool enabled) async {
    if (_disposed || !_loaded || !supported) return;
    _enabled = enabled;
    _problem = null;
    _retryAfter = DateTime.fromMillisecondsSinceEpoch(0);
    _changed();
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_enabledKey, enabled)) {
      throw StateError('Could not save Discord settings');
    }
  }

  void _changed() {
    _poll?.cancel();
    if (_enabled) {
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
        final before = status;
        await _sync();
        if (!_disposed && before != status) notifyListeners();
      }
    } finally {
      _working = false;
    }
  }

  TrackResult? get _playingTrack => _enabled &&
          !_disposed &&
          !_player.resolving &&
          _player.error == null &&
          _player.player.playing &&
          _player.player.processingState == OrchidProcessingState.ready
      ? _player.current
      : null;

  Future<void> _sync() async {
    try {
      if (!_enabled) {
        await _disconnect();
        return;
      }
      // Check the desktop client immediately when opted in, even while idle.
      // The handshake contains no listening data.
      if (_rpc?.isConnected != true) {
        if (DateTime.now().isBefore(_retryAfter)) return;
        await _disconnect();
        if (!_enabled || _disposed) return;
        final rpc = _rpc = _createIpc();
        await rpc.initialize(applicationId).timeout(_timeout);
        if (!_enabled || _disposed || !identical(_rpc, rpc)) return;
        if (!rpc.isConnected) throw StateError('Discord unavailable');
        _problem = null;
      }
      final track = _playingTrack;
      if (track == null) {
        if (_lastPresence != null && _rpc?.isConnected == true) {
          await _rpc!.setActivity(null);
        }
        _lastPresence = null;
        return;
      }
      final title = track.title.trim().characters.take(128).toString();
      final artist = track.artist.trim().characters.take(128).toString();
      final cover = _coverUrl(track.artworkUrl);
      final album = (track.album ?? '').trim().characters.take(128).toString();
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
          previous.$4 == cover &&
          previous.$5 == album &&
          (previous.$3 == end ||
              (previous.$3 != null &&
                  end != null &&
                  (previous.$3! - end).abs() < 3))) {
        return;
      }
      final activity = <String, Object?>{
        'type': 2, // Listening
        'status_display_type': 1, // Use the title in the status line.
        'details': title.isEmpty ? 'Listening to music' : title,
        if (artist.isNotEmpty) 'state': artist,
        if (end != null) 'timestamps': {'start': now - position, 'end': end},
        if (cover != null)
          'assets': {
            'large_image': cover,
            if (album.isNotEmpty) 'large_text': album,
          },
      };
      final rpc = _rpc!;
      try {
        await rpc.setActivity(activity);
      } on StateError {
        // Some desktop clients reject external images. Keep text presence.
        if (cover == null || !rpc.isConnected || _playingTrack != track) {
          rethrow;
        }
        await rpc.setActivity({...activity}..remove('assets'));
      }
      _lastPresence = (title, artist, end, cover, album);
    } catch (_) {
      _problem = _rpc?.isConnected == true
          ? 'Discord didn’t accept the activity. Retrying automatically.'
          : 'Discord not connected. Open the desktop app to reconnect.';
      _retryAfter = DateTime.now().add(const Duration(seconds: 15));
      await _disconnect();
    }
  }

  Future<void> _disconnect() async {
    final rpc = _rpc;
    _rpc = null;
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
