import 'dart:async';

import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart';

import '../services/hls_variant_service.dart';

/// Silently plays Apple Music's animated album artwork when its HLS segments
/// are actually decodable. Falls back to the static cover on MPV errors.
class CanvasVideo extends StatefulWidget {
  final String url;
  final Widget fallback;
  final VoidCallback? onFailure;

  /// Fired after the video has actually rendered its first frame.
  final VoidCallback? onReady;

  /// Prefer a lower-bandwidth HLS stream for fullscreen ambient playback.
  final bool efficient;
  const CanvasVideo({
    super.key,
    required this.url,
    required this.fallback,
    this.onFailure,
    this.onReady,
    this.efficient = false,
  });

  @override
  State<CanvasVideo> createState() => _CanvasVideoState();
}

class _CanvasVideoState extends State<CanvasVideo> with WidgetsBindingObserver {
  bool _background = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _background =
        state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
    if (!_background) _lastProgress = DateTime.now();
  }

  late final mk.Player _video;
  late final VideoController _controller;
  StreamSubscription<String>? _errorSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<bool>? _bufferingSubscription;
  Timer? _stallWatchdog;
  DateTime _lastProgress = DateTime.now();
  Duration _lastPosition = Duration.zero;
  bool _recovering = false;
  int _recoveries = 0;
  DateTime _recoveryWindow = DateTime.now();
  bool _ready = false;
  bool _buffering = false;
  bool _hasRendered = false;
  bool _failed = false;
  int _generation = 0;
  bool _failureReported = false;

  void _reportFailure() {
    if (_failureReported) return;
    _failureReported = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onFailure?.call();
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _video = mk.Player();
    _controller = VideoController(
      _video,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );
    _bufferingSubscription = _video.stream.buffering.listen((buffering) {
      if (mounted && _buffering != buffering) {
        setState(() => _buffering = buffering);
      }
    });
    _positionSubscription = _video.stream.position.listen((position) {
      // Ignore repeat-loop position resets, but count actual forward motion.
      if (position > _lastPosition + const Duration(milliseconds: 150) ||
          position < _lastPosition - const Duration(milliseconds: 500)) {
        _lastProgress = DateTime.now();
        _lastPosition = position;
      }
    });
    // Single-file looping should handle normal EOF itself. Do not restart on
    // completed events: some HLS streams emit one at every normal loop.
    // HLS can silently freeze without emitting an mpv error or completion.
    // Inspect only this standalone silent artwork player, never music audio.
    _stallWatchdog = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || _background || !_ready || _failed || _recovering) return;
      final stalledFor = DateTime.now().difference(_lastProgress);
      if (stalledFor >= const Duration(seconds: 9)) {
        debugPrint('[Orchid Artwork] Canvas stalled for '
            '${stalledFor.inSeconds}s; recovering playback');
        unawaited(_recoverPlayback());
      }
    });
    _errorSubscription = _video.stream.error.listen((message) {
      debugPrint('[Orchid Artwork] MPV error: $message');
      if (!mounted || _background || _failed || _recovering) return;
      // Transient HLS failures should retry before disabling animation.
      unawaited(_recoverPlayback());
    });
    _start();
  }

  Future<void> _recoverPlayback() async {
    if (_recovering || !mounted || _failed) return;
    _recovering = true;
    try {
      // Do not penalize normal HLS loop boundaries across a long session.
      // Only give up after repeated failures within a short interval.
      final now = DateTime.now();
      if (now.difference(_recoveryWindow) > const Duration(seconds: 45)) {
        _recoveryWindow = now;
        _recoveries = 0;
      }
      if (++_recoveries > 3) {
        debugPrint('[Orchid Artwork] Repeated stalls; using still cover');
        setState(() {
          _failed = true;
          _ready = false;
        });
        _reportFailure();
        return;
      }
      // Cover the texture before stopping it: mpv can clear it immediately.
      setState(() => _ready = false);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await _video.stop();
      if (!mounted) return;
      await _start();
    } catch (e) {
      debugPrint('[Orchid Artwork] Recovery failed: $e');
      if (mounted) {
        setState(() {
          _failed = true;
          _ready = false;
        });
        _reportFailure();
      }
    } finally {
      _recovering = false;
    }
  }

  Future<void> _start() async {
    final generation = ++_generation;
    _lastProgress = DateTime.now();
    _lastPosition = Duration.zero;
    _failureReported = false;
    if (mounted) {
      setState(() {
        _ready = false;
        _failed = false;
      });
    }
    try {
      await _video.setVolume(0);
      if (generation != _generation) return;
      await _video.setPlaylistMode(mk.PlaylistMode.single);
      if (generation != _generation) return;
      final playableUrl = await HlsVariantService.instance
          .preferredUrl(widget.url, efficient: widget.efficient);
      if (generation != _generation) return;
      await _video.open(
          mk.Media(playableUrl, httpHeaders: const {
            'User-Agent': 'Mozilla/5.0',
            'Accept': '*/*',
          }),
          play: true);
      if (!mounted || generation != _generation) return;
      // MPV can report "playing" while the texture still contains a black
      // frame. Wait for media_kit_video's actual first-render notification.
      if (!_hasRendered) {
        await _controller.waitUntilFirstFrameRendered
            .timeout(const Duration(seconds: 15));
      } else if (_video.state.position < const Duration(milliseconds: 100)) {
        // media_kit's first-frame future completes only once per controller.
        // After reopening, wait until the new stream is actually advancing.
        await _video.stream.position
            .firstWhere(
                (position) => position >= const Duration(milliseconds: 100))
            .timeout(const Duration(seconds: 15));
      }
      if (!mounted || generation != _generation || _failed) return;
      _hasRendered = true;
      setState(() {
        _buffering = _video.state.buffering;
        _ready = true;
      });
      _lastProgress = DateTime.now();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && generation == _generation && !_failed) {
          widget.onReady?.call();
        }
      });
    } catch (e) {
      debugPrint('[Orchid Artwork] Video could not open: $e');
      if (mounted && generation == _generation) {
        setState(() {
          _failed = true;
          _ready = false;
        });
        _reportFailure();
      }
    }
  }

  @override
  void didUpdateWidget(covariant CanvasVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.url != oldWidget.url ||
        widget.efficient != oldWidget.efficient) {
      // Invalidate any earlier asynchronous HLS load before replacing media.
      ++_generation;
      _recoveries = 0;
      _recoveryWindow = DateTime.now();
      _recovering = false;
      _ready = false;
      final generation = _generation;
      unawaited(WidgetsBinding.instance.endOfFrame.then((_) async {
        if (!mounted || generation != _generation) return;
        await _video.stop();
        if (mounted && generation == _generation) await _start();
      }));
    }
  }

  @override
  void dispose() {
    ++_generation;
    WidgetsBinding.instance.removeObserver(this);
    _stallWatchdog?.cancel();
    _positionSubscription?.cancel();
    _bufferingSubscription?.cancel();
    _errorSubscription?.cancel();
    unawaited(_video.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showCover = !_ready || _failed || _buffering;
    // Keep the video mounted so it can render its first frame. The same
    // local or remote cover masks its texture while buffering.
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!_failed)
            Video(
              controller: _controller,
              controls: NoVideoControls,
              resumeUponEnteringForegroundMode: true,
              fit: BoxFit.cover,
              fill: const Color(0x00000000),
            ),
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: showCover ? 1 : 0,
              duration:
                  showCover ? Duration.zero : const Duration(milliseconds: 280),
              curve: Curves.easeInOut,
              child: widget.fallback,
            ),
          ),
        ],
      ),
    );
  }
}
