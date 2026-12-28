import 'dart:async';
import 'dart:isolate';
import 'dart:developer' show Timeline;

import 'package:miniaudio_player/miniaudio_player.dart' as mini;

import 'spatial_audio.dart';

enum OrchidProcessingState { idle, loading, buffering, ready, completed }

class OrchidPlayerState {
  final OrchidProcessingState processingState;
  final bool playing;
  const OrchidPlayerState(this.processingState, this.playing);
}

// The plugin exposes Futures, but several calls synchronously acquire the
// decoder lock. Keep the engine, its event handlers and disposal off the UI
// isolate. Commands must capture only sendable arguments, never the facade.
typedef _Command = Future<void> Function(_Deck deck);

class _Deck {
  final SendPort events;
  final engine = mini.MiniaudioEngine<String>(
    crossfadeConfig: mini.CrossfadeConfig(
      duration: Duration.zero,
      manualDuration: const Duration(milliseconds: 250),
      curve: mini.CrossfadeCurve.equalPower,
    ),
    pauseOnDeviceChange: true,
  );
  String? active, prepared;
  SpatialAudioMode spatialMode = SpatialAudioMode.off;

  Future<void> setSpatialMode(SpatialAudioMode mode) async {
    await mode.apply(engine);
    spatialMode = mode;
  }

  _Deck(this.events) {
    final stream = engine.stream;
    stream.position.listen((v) => events.send((position: v, sampledAt: Timeline.now)));
    stream.duration.listen((v) => events.send((duration: v)));
    stream.bufferedPosition.listen((v) => events.send((buffered: v)));
    stream.visualizer.listen(events.send);
    stream.playbackState.listen((_) => publish());
    stream.buffering.listen((_) => publish());
    stream.completed.listen((_) => publish());
    stream.playing.listen((_) => publish());
    stream.currentData.listen((key) {
      if (key == null || key == active) return;
      active = key;
      prepared = null;
      events.send((transition: key));
      publish();
    });
  }

  void publish() {
    final state = engine.state;
    final phase = state.completed
        ? OrchidProcessingState.completed
        : state.opening
            ? OrchidProcessingState.loading
            : state.buffering
                ? OrchidProcessingState.buffering
                : active == null
                    ? OrchidProcessingState.idle
                    : OrchidProcessingState.ready;
    events.send(OrchidPlayerState(phase, state.playing));
  }

  Future<void> open(String url, String key) async {
    active = key;
    prepared = null;
    await engine.action.open([
      mini.EngineItem<String>(source: mini.AudioSource(url), data: key),
    ]);
    if (engine.state.phase == mini.EnginePhase.error) {
      throw StateError('Could not open the stream');
    }
    // The Rust engine is created lazily on open. Settings sent before
    // initialization affect Dart state only, so reapply before playback.
    if (spatialMode != SpatialAudioMode.off) await spatialMode.apply(engine);
    events.send((position: engine.state.position, sampledAt: Timeline.now));
    events.send((duration: engine.state.duration));
    publish();
  }

  Future<void> clearPrepared() async {
    if (prepared != null) {
      final index = engine.state.currentIndex + 1;
      if (index >= 0 && index < engine.state.queue.length) {
        await engine.action.removeAt(index);
      }
      prepared = null;
    }
  }

  Future<void> preload(String url, String key) async {
    if (prepared == key || active == key) return;
    await clearPrepared();
    await engine.action.append([
      mini.EngineItem<String>(source: mini.AudioSource(url), data: key),
    ]);
    prepared = key;
  }

  Future<void> play() async {
    await engine.action.play();
    if (engine.state.phase == mini.EnginePhase.error) {
      throw StateError('Could not start playback');
    }
    publish();
  }
}

Future<void> _runAudio(SendPort events) async {
  final commands = ReceivePort();
  final deck = _Deck(events);
  events.send(commands.sendPort);
  // Serialize mutations so an old preload cannot append to a newly opened queue.
  await for (final message in commands) {
    if (message == null) break;
    final (id, command) = message as (int, _Command);
    try {
      await command(deck);
      events.send((id, true));
    } catch (_) {
      // Native errors can contain signed source URLs.
      events.send((id, false));
    }
  }
  commands.close();
  await deck.engine.dispose();
  Isolate.exit();
}

class _AudioWorker {
  final _events = ReceivePort();
  final _ready = Completer<SendPort>();
  final _pending = <int, Completer<void>>{};
  int _nextId = 0;
  bool _closed = false;
  Isolate? _isolate;
  Timer? _shutdown;

  _AudioWorker(void Function(Object) onEvent) {
    _events.listen((event) {
      if (event == null) {
        _shutdown?.cancel();
        _events.close();
        _failPending();
        return;
      }
      if (event is SendPort) {
        if (_closed) {
          event.send(null);
        } else {
          _ready.complete(event);
        }
      } else if (!_closed && event is (int, bool)) {
        final reply = _pending.remove(event.$1);
        if (event.$2) {
          reply?.complete();
        } else {
          reply?.completeError(StateError('Audio command failed'));
        }
      } else if (!_closed && event is! List) {
        onEvent(event as Object);
      }
    });
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      _isolate = await Isolate.spawn(_runAudio, _events.sendPort,
          debugName: 'Orchid audio',
          onExit: _events.sendPort,
          onError: _events.sendPort);
    } catch (_) {
      _events.close();
      _failPending();
    }
  }

  void _failPending() {
    _closed = true;
    final error = StateError('Audio worker stopped');
    if (!_ready.isCompleted) _ready.completeError(error);
    for (final reply in _pending.values) {
      reply.completeError(error);
    }
    _pending.clear();
  }

  Future<void> send(_Command command) async {
    final port = await _ready.future;
    if (_closed) throw StateError('Audio worker stopped');
    final id = ++_nextId;
    final reply = Completer<void>();
    port.send((id, command));
    _pending[id] = reply;
    return reply.future;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    if (_ready.isCompleted) unawaited(_ready.future.then((p) => p.send(null)));
    if (_pending.isNotEmpty) {
      _shutdown = Timer(const Duration(seconds: 3), () {
        _isolate?.kill(priority: Isolate.immediate);
        _events.close();
      });
    }
    _failPending();
  }
}

/// Stable streams and synchronous snapshots for widgets and media controls.
/// A stalled worker can be detached without waiting for native locks.
class OrchidAudioPlayer {
  final _positions = StreamController<Duration>.broadcast();
  final _progress = StreamController<Duration>.broadcast();
  final _durations = StreamController<Duration?>.broadcast();
  final _buffered = StreamController<Duration>.broadcast();
  final _visualizer = StreamController<mini.VisualizerData>.broadcast();
  final _state = StreamController<OrchidPlayerState>.broadcast();
  final _nextTracks = StreamController<String>.broadcast();
  _AudioWorker? _worker;
  bool _disposed = false;
  String? _preloadedKey;
  int _queueRevision = 0;
  bool _hasSource = false;
  mini.AudioDevice? _device;
  Duration _position = Duration.zero, _bufferedPosition = Duration.zero;
  Duration? _duration;
  OrchidPlayerState _snapshot =
      const OrchidPlayerState(OrchidProcessingState.idle, false);

  Stream<String> get trackTransitions => _nextTracks.stream;
  Stream<OrchidPlayerState> get playerStateStream => _state.stream;
  Stream<Duration> get positionStream => _positions.stream;

  /// [positionStream] at the pace a progress bar needs: each half second and
  /// each seek. The engine reports about 30 times a second, and redrawing the
  /// player that often drains the battery without moving the bar a pixel.
  Stream<Duration> get progressStream => _progress.stream;
  Stream<mini.VisualizerData> get visualizerStream => _visualizer.stream;
  Stream<Duration?> get durationStream => _durations.stream;
  Stream<Duration> get bufferedPositionStream => _buffered.stream;
  Duration get position => _position;

  // Anchor the ~30 ms telemetry to the worker's monotonic clock. Starting
  // at delivery time would add main-isolate rendering stalls to lyric lag.
  int? _sampledAt;
  Duration get lyricPosition {
    final sample = _sampledAt;
    if (sample == null || !playing || processingState != OrchidProcessingState.ready) {
      return position;
    }
    // Allow a few missed reports, but freeze on a genuine decoder stall.
    final elapsed = (Timeline.now - sample).clamp(0, 120000);
    final estimate = position + Duration(microseconds: elapsed);
    final end = duration;
    return end != null && end >= position && estimate > end ? end : estimate;
  }

  Duration? get duration => _duration;
  Duration get bufferedPosition => _bufferedPosition;
  bool get playing => _snapshot.playing;
  double get speed => 1.0;
  OrchidProcessingState get processingState => _snapshot.processingState;

  void _setPosition(Duration value) {
    final moved = value.inMilliseconds ~/ 500 != _position.inMilliseconds ~/ 500;
    _positions.add(_position = value);
    if (moved) _progress.add(value);
  }

  void _receive(Object event) {
    if (_disposed) return;
    switch (event) {
      case (position: Duration v, sampledAt: int sampledAt):
        _sampledAt = sampledAt;
        _setPosition(v);
      case (position: Duration v):
        _sampledAt = null;
        _setPosition(v);
      case (duration: Duration v):
        _durations.add(_duration = v == Duration.zero ? null : v);
      case (buffered: Duration v):
        _buffered.add(_bufferedPosition = v);
      case (transition: String key):
        ++_queueRevision;
        _preloadedKey = null;
        _nextTracks.add(key);
      case mini.VisualizerData frame:
        _visualizer.add(frame);
      case OrchidPlayerState state:
        if (!state.playing ||
            state.processingState != OrchidProcessingState.ready) {
          _sampledAt = null;
        }
        _state.add(_snapshot = state);
    }
  }

  Future<void> _send(_Command command) {
    if (_disposed) return Future.value();
    return (_worker ??= _AudioWorker(_receive)).send(command);
  }

  Future<void> recoverEngine() async {
    if (_disposed) return;
    _worker?.close();
    _worker = null;
    _hasSource = false;
    ++_queueRevision;
    _preloadedKey = null;
    _receive((position: Duration.zero));
    _receive((duration: Duration.zero));
    _receive((buffered: Duration.zero));
    _receive(const OrchidPlayerState(OrchidProcessingState.idle, false));
    final device = _device;
    if (device != null) await setAudioDevice(device);
  }

  /// Stop the outgoing item and its queued crossfade before resolving a new
  /// selection. An idle player must not initialize native audio for this.
  Future<void> stopForReplacement() async {
    if (!_hasSource || _worker == null || _disposed) return;
    final revision = ++_queueRevision;
    _preloadedKey = null;
    await _send((deck) async {
      await deck.engine.action.stop();
      await deck.clearPrepared();
      deck.active = null;
      deck.publish();
    });
    if (_disposed || revision != _queueRevision) return;
    _hasSource = false;
    _receive((position: Duration.zero));
    _receive((duration: Duration.zero));
    _receive((buffered: Duration.zero));
    _receive(const OrchidPlayerState(OrchidProcessingState.idle, false));
  }

  Future<void> openTrack(String url, String key) {
    _hasSource = true;
    ++_queueRevision;
    _preloadedKey = null;
    return _send((deck) => deck.open(url, key));
  }

  bool canAdvanceTo(String key) => _preloadedKey == key;
  Future<void> preloadNext(String url, String key) async {
    if (_disposed || _preloadedKey == key) return;
    final revision = _queueRevision;
    await _send((deck) => deck.preload(url, key));
    if (revision == _queueRevision) _preloadedKey = key;
  }

  Future<void> clearPrepared() async {
    ++_queueRevision;
    _preloadedKey = null;
    if (_worker != null) await _send((deck) => deck.clearPrepared());
  }

  Future<void> nextPrepared() => _send((deck) => deck.engine.action.next());
  Future<void> play() => _send((deck) => deck.play());
  Future<void> pause() => _send((deck) async {
        await deck.engine.action.pause();
        deck.publish();
      });
  Future<void> stop() => _send((deck) => deck.engine.action.stop());
  Future<void> seek(Duration value) =>
      _send((deck) => deck.engine.action.seek(value));
  Future<void> setVolume(double v) =>
      _send((deck) => deck.engine.action.setVolume(v));
  Future<void> setCrossfade(Duration v) =>
      _send((deck) => deck.engine.action.setCrossfadeDuration(v));
  Future<void> setSpatialMode(SpatialAudioMode mode) =>
      _send((deck) => deck.setSpatialMode(mode));
  Future<void> setNormalization(bool value) =>
      _send((deck) => deck.engine.action.setVolumeNormalization(value));
  Future<void> setRepeatOne(bool enabled) => _send((deck) => deck.engine.action
      .setLoopMode(enabled ? mini.LoopMode.one : mini.LoopMode.off));
  Future<void> setEq(List<double> gains) => _send((deck) =>
      deck.engine.action.setEqualizer(mini.Equalizer.fromList(gains)));
  Future<void> setEqBand(int band, double db) =>
      _send((deck) => deck.engine.action.setEqualizerBand(band, db));
  Future<List<mini.AudioDevice>> getAudioDevices() =>
      mini.MiniaudioPlayer.getAudioDevices();
  Future<void> setAudioDevice(mini.AudioDevice device) async {
    await _send((deck) => deck.engine.action.setDevice(device));
    _device = device;
  }

  Future<void> dispose() async {
    _disposed = true;
    _worker?.close();
    await _positions.close();
    await _progress.close();
    await _durations.close();
    await _buffered.close();
    await _visualizer.close();
    await _state.close();
    await _nextTracks.close();
  }
}
