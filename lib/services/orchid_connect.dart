import 'dart:async';
import 'dart:math';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/addon.dart';
import 'orchid_account.dart';
import 'player_service.dart';

/// Active Orchid sessions and shared listening. One instance per application
/// shell; only the backend returns remote devices, never fabricated entries.
class OrchidConnect extends ChangeNotifier {
  static OrchidConnect? active;
  OrchidConnect(this.account, this.player) {
    _identity = _accountIdentity;
    account.addListener(_accountChanged);
  }
  final OrchidAccount account;
  final PlayerService player;
  String? deviceId;
  String get displayName {
    if (kIsWeb) return 'Web Player';
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => 'iPhone / iPad',
      TargetPlatform.android => 'Android',
      TargetPlatform.macOS => 'Mac',
      TargetPlatform.windows => 'Windows PC',
      TargetPlatform.linux => 'Linux Desktop',
      _ => 'Orchid',
    };
  }

  String get platform => kIsWeb ? 'web' : defaultTargetPlatform.name;
  List<Map<String, dynamic>> devices = [];
  String? error;
  String? jamId;
  String? jamName;
  bool jamHost = false;
  int jamListeners = 0;
  bool _jamWorking = false, _transferring = false;
  bool get working => _jamWorking || _transferring;
  int _session = 0, _jamGeneration = 0;
  (String?, String?)? _identity;
  (String?, String?)? get _accountIdentity =>
      account.signedIn ? (account.email, account.username) : null;
  void _clearJam() {
    ++_jamGeneration;
    jamId = null;
    jamName = null;
    jamHost = false;
    jamListeners = 0;
    _lastGuestRevision = 0;
    _jamWorking = false;
  }

  void _accountChanged() {
    final identity = _accountIdentity;
    if (_closed || identity == _identity) return;
    _identity = identity;
    ++_session;
    _clearJam();
    devices = [];
    error = null;
    _busy = false;
    _transferring = false;
    notifyListeners();
  }

  bool _current(int session) =>
      !_closed &&
      session == _session &&
      _identity != null &&
      _identity == _accountIdentity;
  bool _inJam(int session, int generation) =>
      _current(session) && generation == _jamGeneration;
  Timer? _timer;
  bool _busy = false;
  bool _closed = false;
  int _lastGuestRevision = 0;
  Future<void> start() async {
    final prefs = await SharedPreferences.getInstance();
    if (_closed) return;
    deviceId = prefs.getString('orchid_connect_device_id');
    if (deviceId == null) {
      final rng = Random.secure();
      final bytes = List<int>.generate(20, (_) => rng.nextInt(256));
      deviceId = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      await prefs.setString('orchid_connect_device_id', deviceId!);
    }
    if (_closed) return;
    _timer?.cancel();
    _timer =
        Timer.periodic(const Duration(seconds: 5), (_) => unawaited(refresh()));
    await refresh();
  }

  Map<String, dynamic> _serializeTrack(TrackResult t) => {
        'id': t.id, 'title': t.title, 'artist': t.artist,
        'album': t.album, 'duration': t.duration, 'artworkUrl': t.artworkUrl,
        // The destination may have different downloads. Resolve by catalog
        // metadata there, preferring its own local copy when available.
        'sourceId':
            t.sourceId == 'orchid-download' ? 'orchid-library' : t.sourceId,
        'sourceName':
            t.sourceId == 'orchid-download' ? 'Library' : t.sourceName,
        'previewUrl': t.previewUrl, 'shareUrl': t.shareUrl,
        'spotifyTrackId': t.spotifyTrackId, 'videoId': t.videoId,
        'fromStreamAddon': t.fromStreamAddon, 'addonBaseUrl': t.addonBaseUrl,
      }..removeWhere((_, value) => value == null);
  Map<String, dynamic> get playback {
    final t = player.current;
    final state = <String, dynamic>{
      'playing': player.player.playing,
      'position': player.player.position.inMilliseconds / 1000,
      'shuffle': player.shuffleEnabled,
      'repeat': player.repeatMode.name,
      'track': t == null ? null : _serializeTrack(t),
      'queue': <Map<String, dynamic>>[],
      'queueIndex': -1,
    };
    if (t == null) return state;
    // The server measures JSON.stringify(...).length in UTF-16 code units.
    // Reserve five digits for the rebased index and count each comma.
    var remaining = 50000 - jsonEncode(state).length - 3;
    final queue = player.queue;
    var index = player.queueIndex;
    if (index < 0 || index >= queue.length || !_same(queue[index], t)) {
      index = queue.indexWhere((item) => _same(item, t));
    }
    if (index < 0) return state;
    final before = <Map<String, dynamic>>[], after = <Map<String, dynamic>>[];
    bool add(int i, List<Map<String, dynamic>> side) {
      final item = _serializeTrack(queue[i]);
      final cost = jsonEncode(item).length + 1;
      if (cost > remaining) return false;
      remaining -= cost;
      side.add(item);
      return true;
    }

    if (!add(index, after)) return state;
    var left = index - 1, right = index + 1;
    while (left >= 0 || right < queue.length) {
      if (right < queue.length && !add(right++, after)) right = queue.length;
      if (left >= 0 && !add(left--, before)) left = -1;
    }
    state['queue'] = [...before.reversed, ...after];
    state['queueIndex'] = before.length;
    return state;
  }

  bool _same(TrackResult? a, TrackResult b) =>
      a?.id == b.id && a?.sourceId == b.sourceId;
  TrackResult? _track(dynamic raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    final id = m['id'],
        title = m['title'],
        artist = m['artist'],
        sourceId = m['sourceId'],
        sourceName = m['sourceName'];
    if (id is! String ||
        title is! String ||
        artist is! String ||
        sourceId is! String ||
        sourceName is! String) {
      return null;
    }
    return TrackResult(
        id: id,
        title: title,
        artist: artist,
        album: m['album'] as String?,
        duration: (m['duration'] as num?)?.toInt(),
        artworkUrl: m['artworkUrl'] as String?,
        previewUrl: m['previewUrl'] as String?,
        shareUrl: m['shareUrl'] as String?,
        spotifyTrackId: m['spotifyTrackId'] as String?,
        videoId: m['videoId'] as String?,
        sourceId: sourceId,
        sourceName: sourceName,
        fromStreamAddon: m['fromStreamAddon'] == true,
        addonBaseUrl: m['addonBaseUrl'] as String?);
  }

  Future<void> _apply(dynamic data, bool Function() valid,
      {bool sync = false}) async {
    final target = data is Map ? _track(data['track']) : null;
    if (target == null) {
      if (sync) return;
      throw const FormatException('Missing playback track');
    }
    final state = Map<String, dynamic>.from(data as Map);
    final raw = state['queue'];
    final queue = <TrackResult>[];
    var index = -1;
    if (raw is List) {
      for (var i = 0; i < raw.length; i++) {
        final item = _track(raw[i]);
        if (item == null) continue;
        if (i == state['queueIndex'] && _same(item, target)) {
          index = queue.length;
        }
        queue.add(item);
      }
    }
    if (index < 0) index = queue.indexWhere((item) => _same(item, target));
    if (index < 0) {
      queue.insert(0, target);
      index = 0;
    }
    queue[index] = target;
    final load = !_same(player.current, target);
    final changed = load ||
        player.queueIndex != index ||
        player.queue.length != queue.length ||
        queue.asMap().entries.any((e) => !_same(player.queue[e.key], e.value));
    if (changed) {
      if (player.radioNextBatch != null) player.stopRadio();
      // Drop any prepared native crossfade before replacing the upcoming list.
      player.clearUpcoming();
      player.queue = queue;
      if (load) {
        // playTrack searches by ID and reshuffles, losing duplicate positions.
        await player.playQueueIndex(index);
        if (!valid()) return;
      } else {
        player.queueIndex = index;
      }
    }
    final requestedRepeat = state['repeat']?.toString();
    final repeat = OrchidRepeatMode.values
            .where((m) => m.name == requestedRepeat)
            .firstOrNull ??
        OrchidRepeatMode.off;
    player.restoreRemoteOptions(
        shuffle: state['shuffle'] == true, repeat: repeat);
    final position = (state['position'] as num?)?.toDouble() ?? 0;
    if ((player.player.position.inMilliseconds / 1000 - position).abs() >
        (sync ? 3 : 0.5)) {
      await player.seek(Duration(milliseconds: (position * 1000).round()));
    }
    if (!valid()) return;
    final playing = state['playing'] == true;
    if (playing != player.player.playing) await player.togglePlayPause();
  }

  Future<void> refresh() async {
    _accountChanged();
    if (_closed || _busy || deviceId == null || !account.signedIn) return;
    final session = _session;
    bool valid() => _current(session);
    _busy = true;
    try {
      await account.connectPost('/devices/heartbeat', {
        'id': deviceId!,
        'name': displayName,
        'platform': platform,
        'playback': playback,
      });
      if (!valid()) return;
      final result = await account.connectGet('/devices');
      if (!valid()) return;
      devices = [
        for (final item in (result['devices'] as List? ?? []))
          if (item is Map) Map<String, dynamic>.from(item)
      ];
      final cmds = await account
          .connectGet('/devices/${Uri.encodeComponent(deviceId!)}/commands');
      if (!valid()) return;
      error = null;
      for (final item in (cmds['commands'] as List? ?? [])) {
        if (item is! Map) continue;
        if (item['type'] == 'transfer') {
          try {
            await _apply(item['playback'], valid);
            if (!valid()) return;
            await account.connectPost(
                '/devices/${Uri.encodeComponent(deviceId!)}/transfer-complete',
                {
                  'sourceId': item['sourceId'],
                });
          } catch (e) {
            if (!valid()) return;
            error = 'Playback transfer failed: $e';
          }
        } else if (item['type'] == 'pause') {
          if (player.player.playing) await player.togglePlayPause();
        }
        if (!valid()) return;
      }
      if (jamId != null && !_jamWorking) {
        await _refreshJam(session, _jamGeneration);
      }
    } catch (e) {
      if (valid()) error = 'Connect unavailable: $e';
    } finally {
      if (valid()) {
        _busy = false;
        notifyListeners();
      }
    }
  }

  Future<void> transferTo(String id) async {
    _accountChanged();
    if (_closed ||
        !account.signedIn ||
        deviceId == null ||
        id == deviceId ||
        _transferring) {
      return;
    }
    final session = _session;
    _transferring = true;
    notifyListeners();
    try {
      await account
          .connectPost('/devices/${Uri.encodeComponent(id)}/transfer', {
        'sourceId': deviceId!,
        'playback': playback,
      });
      if (_current(session)) error = null;
    } catch (e) {
      if (_current(session)) {
        error = 'Unable to transfer: $e';
        rethrow;
      }
    } finally {
      if (_current(session)) {
        _transferring = false;
        notifyListeners();
      }
    }
  }

  Future<void> createJam() => _enterJam(null);
  Future<void> joinJam(String code) => _enterJam(code.trim().toUpperCase());
  Future<void> _enterJam(String? code) async {
    _accountChanged();
    if (_closed || deviceId == null || !account.signedIn) {
      throw StateError('Sign in to join or start a Jam');
    }
    final session = _session, generation = ++_jamGeneration;
    _jamWorking = true;
    notifyListeners();
    try {
      final name = "${account.username ?? 'Orchid'}'s Jam";
      final result = code == null
          ? await account.connectPost('/jams', {
              'deviceId': deviceId!,
              'name': name,
              'playback': playback,
            })
          : await account.connectPost('/jams/${Uri.encodeComponent(code)}/join',
              {'deviceId': deviceId!});
      if (!_inJam(session, generation)) return;
      jamId = code ?? result['jamId'] as String;
      jamName = code == null ? name : null;
      jamListeners = 0;
      jamHost = code == null;
      _lastGuestRevision = 0;
      error = null;
      if (code != null) await _refreshJam(session, generation);
    } catch (e) {
      if (_inJam(session, generation)) rethrow;
    } finally {
      if (_inJam(session, generation)) {
        _jamWorking = false;
        notifyListeners();
      }
    }
  }

  Future<void> _refreshJam(int session, int generation) async {
    bool valid() => _inJam(session, generation);
    if (!valid() || jamId == null || deviceId == null) return;
    final path = '/jams/${Uri.encodeComponent(jamId!)}';
    try {
      if (jamHost) {
        await account
            .connectPut(path, {'deviceId': deviceId!, 'playback': playback});
        if (!valid()) return;
      }
      final result = await account
          .connectGet('$path?deviceId=${Uri.encodeQueryComponent(deviceId!)}');
      if (!valid()) return;
      final jam = Map<String, dynamic>.from(result['jam'] as Map);
      jamName = jam['name'] as String?;
      jamListeners = (jam['listeners'] as num?)?.toInt() ?? 0;
      if (!jamHost) {
        final revision = (jam['updatedAt'] as num?)?.toInt() ?? 0;
        // Sync even if update time did not change: position drifts naturally.
        if (revision >= _lastGuestRevision) {
          _lastGuestRevision = revision;
          final state = Map<String, dynamic>.from(jam['playback'] as Map);
          final elapsed =
              DateTime.now().millisecondsSinceEpoch / 1000 - revision;
          if (state['playing'] == true && state['position'] is num) {
            state['position'] =
                ((state['position'] as num).toDouble() + elapsed.clamp(0, 7))
                    .clamp(0, 86400);
          }
          await _apply(state, valid, sync: true);
        }
      }
    } catch (e) {
      if (!valid()) return;
      if (e is OrchidAuthException && (e.status == 403 || e.status == 404)) {
        _clearJam();
        error = e.message;
        notifyListeners();
        return;
      }
      rethrow;
    }
  }

  Future<void> leaveJam() async {
    _accountChanged();
    if (_closed) return;
    final id = jamId, local = deviceId, session = _session;
    _clearJam();
    final generation = _jamGeneration;
    notifyListeners();
    if (id != null && local != null && _inJam(session, generation)) {
      try {
        await account.connectPost(
            '/jams/${Uri.encodeComponent(id)}/leave', {'deviceId': local});
      } catch (e) {
        if (_inJam(session, generation)) {
          error = 'Could not leave Jam: $e';
          notifyListeners();
        }
      }
    }
  }

  @override
  void dispose() {
    account.removeListener(_accountChanged);
    _closed = true;
    _timer?.cancel();
    super.dispose();
  }
}
