import 'player_glass.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import '../services/orchid_audio_player.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:super_sliver_list/super_sliver_list.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/lyric_beat_pulse.dart';
import '../services/lyrics_appearance.dart';
import '../services/lyrics_service.dart';
import 'lyrics_spring.dart';
import 'orchid_style.dart';

class _Spline {
  final List<double> xs;
  final List<double> ys;
  final List<double> ks;
  _Spline(List<(double, double)> points)
      : xs = points.map((p) => p.$1).toList(),
        ys = points.map((p) => p.$2).toList(),
        ks = _derivatives(points.map((p) => p.$1).toList(), points.map((p) => p.$2).toList());
  double at(double x) {
    if (xs.length <= 1) return ys.isEmpty ? 0 : ys.first;
    var i = 1;
    while (i < xs.length - 1 && xs[i] < x) {
      i++;
    }
    final x0 = xs[i - 1], x1 = xs[i];
    final y0 = ys[i - 1], y1 = ys[i];
    final h = x1 - x0;
    if (h == 0) return y0;
    final t = ((x - x0) / h).clamp(0.0, 1.0);
    final a = ks[i - 1] * h - (y1 - y0);
    final b = -ks[i] * h + (y1 - y0);
    return (1 - t) * y0 + t * y1 + t * (1 - t) * (a * (1 - t) + b * t);
  }

  static List<double> _derivatives(List<double> xs, List<double> ys) {
    final n = xs.length;
    if (n <= 1) return List.filled(n, 0);
    final a = List.filled(n, 0.0);
    final b = List.filled(n, 0.0);
    final c = List.filled(n, 0.0);
    final r = List.filled(n, 0.0);
    for (var i = 0; i < n; i++) {
      if (i == 0) {
        final h = xs[1] - xs[0];
        b[i] = 2 / h; c[i] = 1 / h; r[i] = 3 * (ys[1] - ys[0]) / (h * h);
      } else if (i == n - 1) {
        final h = xs[i] - xs[i - 1];
        a[i] = 1 / h; b[i] = 2 / h; r[i] = 3 * (ys[i] - ys[i - 1]) / (h * h);
      } else {
        final h0 = xs[i] - xs[i - 1];
        final h1 = xs[i + 1] - xs[i];
        a[i] = 1 / h0; b[i] = 2 * (1 / h0 + 1 / h1); c[i] = 1 / h1;
        r[i] = 3 * ((ys[i] - ys[i - 1]) / (h0 * h0) + (ys[i + 1] - ys[i]) / (h1 * h1));
      }
    }
    for (var i = 1; i < n; i++) {
      final m = a[i] / b[i - 1];
      b[i] -= m * c[i - 1];
      r[i] -= m * r[i - 1];
    }
    final k = List.filled(n, 0.0);
    k[n - 1] = r[n - 1] / b[n - 1];
    for (var i = n - 2; i >= 0; i--) {
      k[i] = (r[i] - c[i] * k[i + 1]) / b[i];
    }
    return k;
  }
}

class _Curves {
  static final scale = _Spline([(0, 0.92), (0.55, 1.18), (1, 1.02)]);
  static final yOffset = _Spline([(0, 1.0 / 100), (0.9, -(1.0 / 50)), (1, 0)]);
  static final glow = _Spline([(0, 0), (0.12, 1), (0.55, 1), (1, 0)]);
  static final letterScale = _Spline([(0, 0.9), (0.55, 1.32), (1, 1.04)]);
  static final letterYOffset = _Spline([(0, 1.0 / 100), (0.9, -(1.0 / 48)), (1, 0)]);
  static final dotScale = _Spline([(0, 0.75), (0.7, 1.05), (1, 1)]);
  static final dotYOffset = _Spline([(0, 0), (0.9, -0.12), (1, 0)]);
  static final dotGlow = _Spline([(0, 0), (0.6, 1), (1, 1)]);
  static final dotOpacity = _Spline([(0, 0.35), (0.6, 1), (1, 1)]);
  static final simpleYOffset = _Spline([(0, 1.0 / 100), (1, -0.033)]);
  static const notSungOpacity = 0.51;
  static const activeOpacity = 1.0;
  static const sungOpacity = 0.497;
  static const blurMultiplier = 0.35;
  static double get maxBlur => 1.8;
  static const leadLit = 0.85;
  static const leadUnlit = 0.5;
  static const bgLit = 0.6;
  static const bgUnlit = 0.3;
  static const simpleLeadLit = 1.0;
  static const simpleLeadUnlit = 0.3;
  static const fillFade = 0.2;
  static const simpleFillFade = 0.5;
  static const preHiddenDots = 0.5;
  static const emphasizeEndSub = 0.25;
}

double _progress(double t, double start, double end) {
  if (t <= start) return 0;
  if (t >= end) return 1;
  final d = end - start;
  if (d <= 0) return 1;
  return ((t - start) / d).clamp(0.0, 1.0);
}

enum _SylState { notSung, active, sung }

_SylState _state(double t, double start, double end) {
  if (t < start) return _SylState.notSung;
  if (t >= end) return _SylState.sung;
  return _SylState.active;
}

double _safe01(double v, [double fallback = 1.0]) {
  if (!v.isFinite) return fallback;
  return v.clamp(0.0, 1.0);
}

double _safeScale(double v, [double fallback = 1.0]) {
  if (!v.isFinite) return fallback;
  return v.clamp(0.5, 2.5);
}

double _safeOffset(double v) {
  if (!v.isFinite) return 0.0;
  return v.clamp(-40.0, 40.0);
}

class KaraokeLyrics extends StatefulWidget {
  final OrchidAudioPlayer player;
  final LyricsResult? lyrics;
  final bool loading;
  final double fontScale;
  const KaraokeLyrics({super.key, required this.player, required this.lyrics, this.loading = false, this.fontScale = 1});
  @override
  State<KaraokeLyrics> createState() => _KaraokeLyricsState();
}

class _KaraokeLyricsState extends State<KaraokeLyrics> with WidgetsBindingObserver {
  final _scroll = ScrollController(keepScrollOffset: false);
  final _list = ListController();
  final _rowKeys = <int, GlobalKey>{};
  final _appearance = LyricsAppearance.instance;
  final _beat = LyricBeatPulse();
  final _beatClock = Stopwatch()..start();
  StreamSubscription<Object?>? _visualizer;
  double get _beatTime => _beatClock.elapsedMicroseconds / 1e6;
  Timer? _resumeFollow;
  bool _userScrolling = false;
  int _lastActive = -1;
  Timer? _clock;
  Duration? _clockPeriod;
  bool _onScreen = true;
  bool _foreground = true;
  double _drawnTime = double.nan;
  int _drawnFocus = -1;
  int _drawnFollow = -1;
  // Checks left for words and dots to ease out after a pause or seek.
  int _settling = 0;
  Duration _lastFrame = Duration.zero;
  double _lastDt = 1 / 60;
  double _pinchScale = 1.0;
  double _basePinch = 1.0;
  double _frameTime = 1 / 60;
  double _presentationLead = 0;
  String? _copyHint;

  @override
  void initState() {
    super.initState();
    _appearance.load();
    _appearance.addListener(_onAppearance);
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || _isForeground(lifecycle);
    _listenForBeats();
  }

  static bool _isForeground(AppLifecycleState state) =>
      state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _onScreen = TickerMode.valuesOf(context).enabled;
    _runClock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = _isForeground(state);
    _runClock();
  }

  void _listenForBeats() {
    unawaited(_visualizer?.cancel());
    _visualizer = null;
    _beat.reset();
    if (widget.loading || !(widget.lyrics?.lines.any((line) => line.isInterlude) ?? false)) return;
    // Miniaudio enables its visualizer only while there are listeners.
    _visualizer = widget.player.visualizerStream.listen((frame) {
      if (!widget.player.playing) {
        _beat.reset();
        return;
      }
      _beat.sample(_beatTime, frame.hz31 * 0.2 + frame.hz63 * 0.5 + frame.hz125 * 0.3);
    });
  }

  void _onAppearance() {
    // Font and spacing changes can move the current line out of view.
    if (mounted) setState(() => _lastActive = -1);
  }

  bool get _wordTimed =>
      widget.lyrics?.lines.any((line) => line.hasSyllables) ?? false;

  double _now() => _appearance.lyricTime(widget.player.lyricPosition) +
      (widget.player.playing ? _presentationLead : 0.0);

  /// The row to scroll to. The next line moves into place before its onset.
  int _followIndex(LyricsResult result, int focus, double t) {
    final next = focus + 1;
    return widget.player.playing && next < result.lines.length &&
        result.lines[next].start > t && result.lines[next].start <= t + .14
        ? next : focus;
  }

  // A Ticker would redraw the whole screen on every display refresh, 120
  // times a second on some phones, even for paused or untimed lyrics. This
  // clock only checks the time; [_tick] asks for a frame if something moved.
  void _runClock() {
    final lines = widget.lyrics?.lines ?? const <LyricLine>[];
    final Duration? period;
    if (lines.isEmpty || widget.loading || !_onScreen || !_foreground) {
      period = null;
    } else if (_settling > 0) {
      period = const Duration(milliseconds: 16);
    } else if (!widget.player.playing) {
      period = const Duration(milliseconds: 100);
    } else {
      period = const Duration(milliseconds: 33);
    }
    if (period == _clockPeriod) return;
    _clock?.cancel();
    _clockPeriod = period;
    _clock = period == null ? null : Timer.periodic(period, (_) => _tick());
  }

  void _tick() {
    final result = widget.lyrics;
    if (!mounted || result == null) return;
    final t = _now();
    final focus = result.lineIndexAt(t);
    final animated =
        _wordTimed || (focus >= 0 && result.lines[focus].isInterlude);
    if (animated && (widget.player.playing || t != _drawnTime)) {
      _settling = 45;
    } else if (_settling > 0) {
      _settling--;
    }
    if (_settling > 0 || focus != _drawnFocus ||
        _followIndex(result, focus, t) != _drawnFollow) {
      setState(() {});
    }
    _runClock();
  }

  void _measureFrame() {
    final stamp = WidgetsBinding.instance.currentFrameTimeStamp;
    final elapsed = (stamp - _lastFrame).inMicroseconds / 1e6;
    if (elapsed <= 0) return;
    _lastFrame = stamp;
    _lastDt = elapsed.clamp(0.0, 0.25);
    const expected = 1 / 60;
    if (_wordTimed && elapsed > 0.006 && elapsed < 0.25) {
      _frameTime += (elapsed - _frameTime) * (elapsed > _frameTime ? 0.3 : 0.08);
      _presentationLead = (1.5 * (_frameTime - expected * 1.1)).clamp(0.0, 0.15);
    }
  }

  @override
  void didUpdateWidget(covariant KaraokeLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.lyrics, widget.lyrics)) {
      _rowKeys.clear();
      _resumeFollow?.cancel();
      _userScrolling = false;
      _lastActive = -1;
    }
    _runClock();
    if (!identical(oldWidget.lyrics, widget.lyrics) ||
        !identical(oldWidget.player, widget.player) || oldWidget.loading != widget.loading) {
      _listenForBeats();
    }
  }

  @override
  void dispose() {
    _appearance.removeListener(_onAppearance);
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    _resumeFollow?.cancel();
    unawaited(_visualizer?.cancel());
    _list.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _pauseFollow({bool scrolling = false}) {
    _userScrolling = true;
    _resumeFollow?.cancel();
    if (!scrolling) {
      _resumeFollow = Timer(const Duration(seconds: 4), _restartFollow);
    }
  }

  void _restartFollow() {
    if (!mounted) return;
    setState(() {
      _userScrolling = false;
      _lastActive = -1;
    });
  }

  void _maybeFollow(int activeIdx) {
    if (_userScrolling || activeIdx < 0 || activeIdx == _lastActive) return;
    _lastActive = activeIdx;
    final result = widget.lyrics;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _userScrolling || _lastActive != activeIdx ||
          !identical(widget.lyrics, result)) {
        return;
      }
      if (!_scroll.hasClients || !_list.isAttached) {
        _lastActive = -1;
        return;
      }
      const alignment = 0.35;
      final range = _list.visibleRange;
      final row = _rowKeys[activeIdx]?.currentContext?.findRenderObject();
      if (row != null && row.attached && range != null &&
          activeIdx >= range.$1 - 1 && activeIdx <= range.$2 + 1) {
        // Animate the single viewport in place, even for the next cached row.
        unawaited(_scroll.position.ensureVisible(row, alignment: alignment,
          duration: const Duration(milliseconds: 190), curve: Curves.easeOutCubic));
      } else {
        // Seek directly to distant lyrics without sweeping over intervening lines.
        _list.jumpToItem(index: activeIdx, scrollController: _scroll, alignment: alignment);
      }
    });
  }

  Future<void> _seekTo(double seconds) async {
    await widget.player.seek(Duration(milliseconds: (seconds * 1000).round()));
  }

  Future<void> _copyLine(String text) async {
    if (text.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.lightImpact();
    setState(() => _copyHint = 'Copied');
    Future.delayed(const Duration(seconds: 1), () { if (mounted) setState(() => _copyHint = null); });
  }

  Future<void> _shareOrCopyLine(String text) async {
    if (text.trim().isEmpty) return;
    HapticFeedback.mediumImpact();
    try {
      await Share.share(text.trim());
      if (mounted) setState(() => _copyHint = 'Shared');
    } catch (_) {
      await _copyLine(text);
      return;
    }
    Future.delayed(const Duration(seconds: 1), () {
      if (mounted) setState(() => _copyHint = null);
    });
  }

  Widget _maybeBlur(double blur, Widget child) {
    // Distance blur disabled: ImageFiltered on every ListView row + 60fps ticker
    // was spamming painting asserts and killing frame times on full-screen lyrics.
    return child;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loading) {
      return Center(child: Semantics(
        label: 'Loading lyrics', child: const OrchidLoadingIndicator()));
    }
    final result = widget.lyrics;
    if (result == null || !result.hasAny) {
      return const Center(child: FittedBox(fit: BoxFit.scaleDown,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          PlayerGlass(radius: 32, child: SizedBox.square(dimension: 64,
            child: Icon(LucideIcons.messageSquareQuote, size: 28))),
          SizedBox(height: 12),
          Text('No lyrics found.', style: TextStyle(
            fontSize: 17, fontWeight: FontWeight.w600)),
        ]),
      ));
    }
    if (result.lines.isEmpty) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: SingleChildScrollView(child: Text(result.displayText,
          style: TextStyle(fontSize: _appearance.fontSize * widget.fontScale,
            fontWeight: _appearance.weight, letterSpacing: -.45, height: 1.4)))),
        const SizedBox(height: 8),
        _AttributionBar(result: result),
      ]);
    }

    final a = _appearance;
    final hasDuets = result.lines.any((l) => l.oppositeAligned);
    _measureFrame();
    final t = _drawnTime = _now();
    final focusIdx = result.lineIndexAt(t);
    final beat = widget.player.playing ? _beat.strengthAt(_beatTime) : 0.0;
    final fontSize = a.fontSize * _pinchScale * widget.fontScale;
    // Word fill and focus stay tied to the unmodified lyric clock, including
    // on paused seeks; only scrolling anticipates the next line.
    _drawnFocus = focusIdx;
    _maybeFollow(_drawnFollow = _followIndex(result, focusIdx, t));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_copyHint != null)
        Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(_copyHint!).xSmall().muted().center()),
      Expanded(
        child: GestureDetector(
          onScaleStart: (_) => _basePinch = _pinchScale,
          onScaleUpdate: (d) {
            if (d.pointerCount >= 2) {
              setState(() => _pinchScale = (_basePinch * d.scale).clamp(0.7, 2.2));
            }
          },
          onScaleEnd: (_) => setState(() => _lastActive = -1),
          child: Listener(
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) _pauseFollow();
            },
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if ((n is ScrollStartNotification && n.dragDetails != null) ||
                    (n is ScrollUpdateNotification && n.dragDetails != null)) {
                  _pauseFollow(scrolling: true);
                } else if (n is ScrollEndNotification && _userScrolling) {
                  _pauseFollow();
                }
                return false;
              },
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter,
                  colors: [Color(0x00FFFFFF), Color(0xFFFFFFFF),
                    Color(0xFFFFFFFF), Color(0x00FFFFFF)],
                  stops: [0, .065, .92, 1],
                ).createShader(bounds),
                child: SuperListView.builder(
                key: ObjectKey(result),
                controller: _scroll,
                listController: _list,
                padding: const EdgeInsets.symmetric(vertical: 28),
                itemCount: result.lines.length,
                itemBuilder: (context, i) {
                final line = result.lines[i];
                final rowKey = _rowKeys.putIfAbsent(i, GlobalKey.new);
                final isFocus = i == focusIdx;
                final distance = focusIdx < 0 ? 0 : (i - focusIdx).abs();
                final lineState = _state(t, line.start, line.end);
                final effectiveState = isFocus && lineState == _SylState.sung
                    ? (focusIdx < result.lines.length - 1 && t < result.lines[focusIdx + 1].start
                        ? _SylState.active
                        : lineState)
                    : (isFocus && lineState == _SylState.notSung && t >= line.start
                        ? _SylState.active
                        : lineState);

                if (line.isInterlude) {
                  final active = line.activeAt(t);
                  final preHidden = t > line.end - _Curves.preHiddenDots;
                  return IgnorePointer(
                    key: rowKey,
                    ignoring: !active,
                    child: Opacity(
                      opacity: (active || distance <= 1) ? 1 : 0,
                      child: _InterludeDots(
                        dots: line.interludeDots, t: t, active: active && !preHidden,
                        beat: active && !preHidden ? beat : 0,
                        dt: _lastDt, simple: a.simpleMode, glowScale: a.glowScale,
                      ),
                    ),
                  );
                }

                double opacity;
                switch (effectiveState) {
                  case _SylState.notSung: opacity = _Curves.notSungOpacity;
                  case _SylState.active: opacity = _Curves.activeOpacity;
                  case _SylState.sung: opacity = _Curves.sungOpacity;
                }
                final bright = a.inactiveBrightness.isFinite ? a.inactiveBrightness : 1.0;
                opacity = _safe01(1 - (1 - opacity) * (2 - bright), 0.5);
                if (opacity < 0.05) opacity = 0.05;
                if (!line.hasSyllables && isFocus) opacity = 1.0;

                final blur = (a.blurEnabled && !isFocus && distance > 1)
                    ? math.min(_Curves.blurMultiplier * (distance - 1), _Curves.maxBlur) * a.blurScale
                    : 0.0;

                final cqw = fontSize * 0.18;
                EdgeInsets insets;
                if (a.centered) {
                  insets = EdgeInsets.symmetric(horizontal: cqw * 5);
                } else if (hasDuets) {
                  insets = line.oppositeAligned
                      ? EdgeInsets.only(left: cqw * 15)
                      : EdgeInsets.only(right: cqw * 15);
                } else {
                  insets = EdgeInsets.only(right: cqw * 5);
                }

                // The detector wraps the padding (not the other way round) and
                // is opaque, so the whole row (gaps between words, the space
                // beside short lines, the space between lines) is one click
                // target, and the cursor shows it.
                return RepaintBoundary(
                  key: rowKey,
                  child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _seekTo(line.start),
                        onLongPress: () => _shareOrCopyLine(line.text),
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 6 * a.lineSpacingScale).add(insets),
                          child: Opacity(
                            opacity: opacity,
                            child: _maybeBlur(
                              blur,
                              _LyricLineView(
                                line: line, t: t, dt: _lastDt,
                                isActiveLine: isFocus && effectiveState == _SylState.active,
                                isPast: effectiveState == _SylState.sung || (focusIdx >= 0 && i < focusIdx),
                                fontSize: fontSize, appearance: a,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                );
                },
              )),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      _AttributionBar(result: result),
    ]);
  }
}

class _InterludeDots extends StatefulWidget {
  final List<LyricSyllable> dots;
  final double t;
  final bool active;
  final double dt;
  final bool simple;
  final double glowScale;
  final double beat;
  const _InterludeDots({required this.dots, required this.t, required this.active, required this.dt, required this.simple, required this.glowScale, required this.beat});
  @override
  State<_InterludeDots> createState() => _InterludeDotsState();
}

class _InterludeDotsState extends State<_InterludeDots> {
  final _springs = <GlyphSprings>[];
  double _groupScale = 0;
  @override
  Widget build(BuildContext context) {
    while (_springs.length < widget.dots.length) {
      _springs.add(GlyphSprings());
    }
    final targetGroup = widget.active ? 1.0 : 0.0;
    final dt = widget.dt.isFinite && widget.dt > 0 ? widget.dt.clamp(0.0, 0.05) : 1 / 60;
    _groupScale += (targetGroup - _groupScale) * (1 - math.exp(-dt / (widget.active ? 0.3 : 0.4)));
    if (!_groupScale.isFinite) _groupScale = targetGroup;
    final scheme = Theme.of(context).colorScheme;
    final pulseScale = widget.simple ? 1.0 : 1.0 + 0.16 * widget.beat;
    return Opacity(
      opacity: _safe01(_groupScale, 0.0),
      child: Transform.scale(
        scale: _safeScale((0.85 + 0.15 * _groupScale) * pulseScale),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < widget.dots.length; i++)
                Builder(builder: (_) {
                  final d = widget.dots[i];
                  final st = _state(widget.t, d.start, d.end);
                  final p = switch (st) {
                    _SylState.notSung => 0.0,
                    _SylState.sung => 1.0,
                    _SylState.active => _progress(widget.t, d.start, d.end),
                  };
                  final (sc, y, gl) = widget.simple
                      ? (1.0, 0.0, 0.0)
                      : _springs[i].step(scaleGoal: _Curves.dotScale.at(p), yGoal: _Curves.dotYOffset.at(p), glowGoal: _Curves.dotGlow.at(p), dt: dt);
                  final baseOpacity = _Curves.dotOpacity.at(p);
                  final op = baseOpacity + (1 - baseOpacity) * 0.45 * widget.beat;
                  return Transform.translate(
                    offset: Offset(0, _safeOffset(-y * 22)),
                    child: Transform.scale(
                      scale: _safeScale(sc),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text('•', style: TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w700,
                          color: scheme.foreground.withValues(alpha: _safe01(op, 0.5)),
                          shadows: (gl.isFinite && widget.glowScale.isFinite && gl * widget.glowScale > 0.05)
                              ? [Shadow(color: scheme.foreground.withValues(alpha: _safe01(gl * 0.9 * widget.glowScale, 0)), blurRadius: ((4 + 6 * gl) / 2).clamp(0.0, 24.0))]
                              : null,
                        )),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}

enum _GlowKind { syllable, letter }

class _LyricLineView extends StatelessWidget {
  final LyricLine line;
  final double t;
  final double dt;
  final bool isActiveLine;
  final bool isPast;
  final double fontSize;
  final LyricsAppearance appearance;
  const _LyricLineView({required this.line, required this.t, required this.dt, required this.isActiveLine, required this.isPast, required this.fontSize, required this.appearance});

  /// Groups syllable indices into words. A syllable with `isPartOfWord` set
  /// continues into the next one; the word ends at the first syllable without
  /// it (that one also carries the trailing space).
  static List<List<int>> _wordGroups(List<LyricSyllable> syls) {
    final groups = <List<int>>[];
    var current = <int>[];
    for (var i = 0; i < syls.length; i++) {
      current.add(i);
      if (!syls[i].isPartOfWord) {
        groups.add(current);
        current = <int>[];
      }
    }
    if (current.isNotEmpty) groups.add(current);
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final centered = appearance.centered;
    final align = centered ? CrossAxisAlignment.center : (line.oppositeAligned ? CrossAxisAlignment.end : CrossAxisAlignment.start);
    final wrapAlign = centered ? WrapAlignment.center : (line.oppositeAligned ? WrapAlignment.end : WrapAlignment.start);

    Widget body;
    if (!line.hasSyllables) {
      // A line timestamp gives no word timing. Highlight the whole row
      // without scaling past its layout bounds or dimming wrapped words.
      body = Text(
        line.text,
        textAlign: centered
            ? TextAlign.center
            : (line.oppositeAligned ? TextAlign.right : TextAlign.left),
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: appearance.weight,
          color: Theme.of(context).colorScheme.foreground,
          height: 1.3,
        ),
      );
    } else {
      final activeSyl = isActiveLine ? line.activeLeadIndex(t) : -1;
      // Spacing between words comes from the trailing space on each word's
      // last syllable, so the Wrap adds none of its own and syllables of one
      // word are kept together in a Row (no gap, no mid-word line break).
      body = Column(crossAxisAlignment: align, children: [
        Wrap(alignment: wrapAlign, crossAxisAlignment: WrapCrossAlignment.center, spacing: 0, children: [
          for (final group in _wordGroups(line.lead))
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (final i in group)
                _SyllableGlyph(
                  key: ValueKey('L${line.start}_$i'),
                  syllable: line.lead[i], t: t, dt: dt,
                  forceActive: i == activeSyl && isActiveLine,
                  forcePast: isPast || (isActiveLine && activeSyl >= 0 && i < activeSyl),
                  compact: false,
                  nextStart: i + 1 < line.lead.length ? line.lead[i + 1].start : null,
                  fontSize: fontSize, appearance: appearance,
                ),
            ]),
        ]),
        if (line.background.isNotEmpty) ...[
          const SizedBox(height: 2),
          Wrap(alignment: wrapAlign, spacing: 0, children: [
            for (final group in _wordGroups(line.background))
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (final i in group)
                  _SyllableGlyph(
                    key: ValueKey('B${line.start}_$i'),
                    syllable: line.background[i], t: t, dt: dt,
                    forceActive: line.background[i].timedAt(t),
                    forcePast: t >= line.background[i].end,
                    compact: true,
                    nextStart: i + 1 < line.background.length ? line.background[i + 1].start : null,
                    fontSize: fontSize * 0.75, appearance: appearance,
                  ),
              ]),
          ]),
        ],
      ]);
    }

    final translation = appearance.showTranslations ? line.translatedText : null;
    return Column(crossAxisAlignment: align, children: [
      body,
      if (translation != null && translation.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(translation,
            textAlign: centered ? TextAlign.center : (line.oppositeAligned ? TextAlign.right : TextAlign.left),
            style: TextStyle(fontSize: fontSize * 0.55 * appearance.translationScale, fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.foreground.withValues(alpha: 0.55)),
          ),
        ),
    ]);
  }
}

class _SyllableGlyph extends StatefulWidget {
  final LyricSyllable syllable;
  final double t;
  final double dt;
  final bool forceActive;
  final bool forcePast;
  final bool compact;
  final double? nextStart;
  final double fontSize;
  final LyricsAppearance appearance;
  const _SyllableGlyph({super.key, required this.syllable, required this.t, required this.dt, required this.forceActive, required this.forcePast, required this.compact, this.nextStart, required this.fontSize, required this.appearance});
  @override
  State<_SyllableGlyph> createState() => _SyllableGlyphState();
}

class _SyllableGlyphState extends State<_SyllableGlyph> {
  final _springs = GlyphSprings();
  @override
  Widget build(BuildContext context) {
    final syllable = widget.syllable;
    final t = widget.t;
    final simple = widget.appearance.simpleMode;
    final effectiveEnd = widget.nextStart != null ? math.max(syllable.end, widget.nextStart!) : syllable.end;
    final st = widget.forcePast ? _SylState.sung : (widget.forceActive ? _SylState.active : _state(t, syllable.start, effectiveEnd));
    final p = switch (st) {
      _SylState.notSung => 0.0,
      _SylState.sung => 1.0,
      _SylState.active => _progress(t, syllable.start, syllable.end),
    };
    final fade = simple ? _Curves.simpleFillFade : _Curves.fillFade;
    // Align the center of the feathered edge with the sung portion. Starting
    // a full fade-width outside the glyph delayed simple mode especially.
    final gradient = switch (st) {
      _SylState.notSung => -fade,
      _SylState.sung => 1.0,
      _SylState.active => p - fade / 2,
    };
    double scaleGoal, yGoal, glowGoal;
    if (simple) {
      scaleGoal = 1; yGoal = st == _SylState.notSung ? 0 : _Curves.simpleYOffset.at(p); glowGoal = 0;
    } else {
      scaleGoal = st == _SylState.notSung ? 1.0 : _Curves.scale.at(p);
      yGoal = st == _SylState.notSung ? 0.0 : _Curves.yOffset.at(p);
      glowGoal = st == _SylState.notSung ? 0.0 : _Curves.glow.at(p);
    }
    final dt = widget.dt.isFinite && widget.dt > 0 ? widget.dt.clamp(0.0, 0.05) : 1 / 60;
    final (scale, y, glowRaw) = _springs.step(scaleGoal: scaleGoal, yGoal: yGoal, glowGoal: glowGoal, dt: dt);
    final glow = glowRaw * (widget.appearance.glowScale.isFinite ? widget.appearance.glowScale : 1.0);
    final fontSize = widget.fontSize.isFinite && widget.fontSize > 0 ? widget.fontSize : 18.0;
    final lit = widget.compact ? _Curves.bgLit : (simple ? _Curves.simpleLeadLit : _Curves.leadLit);
    final unlit = widget.compact ? _Curves.bgUnlit : (simple ? _Curves.simpleLeadUnlit : _Curves.leadUnlit);
    final emphasize = !widget.compact && !simple && (syllable.end - syllable.start) >= 1.0 && syllable.text.runes.length > 1 && st == _SylState.active;
    final displayText = widget.appearance.showTransliteration && syllable.transliteratedText != null && syllable.transliteratedText!.isNotEmpty
        ? syllable.transliteratedText! : syllable.text;
    final display = !syllable.isPartOfWord ? '$displayText ' : displayText;
    if (emphasize) {
      final emphEnd = math.max(syllable.start + 0.05, syllable.end - _Curves.emphasizeEndSub);
      return _EmphasizedWord(text: display, t: t, start: syllable.start, end: emphEnd, fontSize: fontSize, lit: lit, unlit: unlit, glowScale: widget.appearance.glowScale, weight: widget.appearance.weight);
    }
    return Transform.translate(
      offset: Offset(0, _safeOffset(-y * fontSize)),
      child: Transform.scale(
        scale: _safeScale(scale), filterQuality: FilterQuality.medium,
        child: _FilledText(text: display, fontSize: fontSize, fontWeight: widget.compact ? FontWeight.w600 : widget.appearance.weight, gradient: gradient, lit: lit, unlit: unlit, fade: fade, glow: glow, glowKind: _GlowKind.syllable),
      ),
    );
  }
}

class _EmphasizedWord extends StatelessWidget {
  final String text; final double t; final double start; final double end; final double fontSize; final double lit; final double unlit; final double glowScale; final FontWeight weight;
  const _EmphasizedWord({required this.text, required this.t, required this.start, required this.end, required this.fontSize, required this.lit, required this.unlit, required this.glowScale, required this.weight});
  @override
  Widget build(BuildContext context) {
    final chars = text.characters.toList();
    if (chars.isEmpty) return const SizedBox.shrink();
    final dur = (end - start).clamp(0.001, 60.0);
    final letterDur = dur / chars.length;
    final activeLetter = t < start || t >= end
        ? -1 : ((t - start) / letterDur).floor().clamp(0, chars.length - 1);
    final activeP = activeLetter < 0 ? 0.0
        : _progress(t, start + activeLetter * letterDur, start + (activeLetter + 1) * letterDur);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < chars.length; i++)
        Builder(builder: (context) {
          final ls = start + i * letterDur;
          final le = ls + letterDur;
          final st = _state(t, ls, le);
          final restScale = _Curves.letterScale.at(0);
          final restY = _Curves.letterYOffset.at(0);
          final restGlow = _Curves.glow.at(0);
          double targetScale = restScale, targetY = restY, targetGlow = restGlow, gradient;
          if (t < start) {
            gradient = -0.2;
          } else if (t >= end) {
            targetScale = _Curves.letterScale.at(1); targetY = _Curves.letterYOffset.at(1); targetGlow = _Curves.glow.at(1); gradient = 1;
          } else if (activeLetter >= 0) {
            final baseScale = _Curves.letterScale.at(activeP);
            final baseY = _Curves.letterYOffset.at(activeP);
            final baseGlow = _Curves.glow.at(activeP);
            final d = (i - activeLetter).abs().toDouble();
            final falloff = math.max(0.0, 1 / (1 + math.pow(d, 2.8)));
            final glowFalloff = math.max(0.0, 1 / (1 + d * 0.9));
            targetScale = restScale + (baseScale - restScale) * falloff;
            targetY = restY + (baseY - restY) * falloff;
            targetGlow = restGlow + (baseGlow - restGlow) * glowFalloff;
            if (st == _SylState.active && i == activeLetter) {
              gradient = -0.2 + 1.2 * math.sin(activeP * math.pi / 2);
            } else if (st == _SylState.sung) {
              gradient = 1;
            } else {
              gradient = -0.2;
            }
          } else {
            gradient = st == _SylState.sung ? 1.0 : -0.2;
          }
          return Transform.translate(
            offset: Offset(0, _safeOffset(-targetY * fontSize)),
            child: Transform.scale(
              scale: _safeScale(targetScale), filterQuality: FilterQuality.medium,
              child: _FilledText(text: chars[i], fontSize: fontSize, fontWeight: weight, gradient: gradient, lit: lit, unlit: unlit, fade: _Curves.fillFade, glow: targetGlow * glowScale, glowKind: _GlowKind.letter),
            ),
          );
        }),
    ]);
  }
}

class _FilledText extends StatelessWidget {
  final String text; final double fontSize; final FontWeight fontWeight; final double gradient; final double lit; final double unlit; final double fade; final double glow; final _GlowKind glowKind;
  const _FilledText({required this.text, required this.fontSize, required this.fontWeight, required this.gradient, required this.lit, required this.unlit, required this.fade, required this.glow, required this.glowKind});
  double _glowRadius() => switch (glowKind) { _GlowKind.syllable => (4 + 2 * glow) / 2, _GlowKind.letter => (4 + 12 * glow) / 2 };
  double _glowOpacity() {
    if (!glow.isFinite) return 0.0;
    final v = switch (glowKind) { _GlowKind.syllable => glow * 0.35, _GlowKind.letter => glow * 1.85 };
    return _safe01(v, 0.0);
  }
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final g = gradient.isFinite ? gradient : 0.0;
    final f = fade.isFinite ? fade : 0.2;
    final fillPos = g.clamp(-0.5, 1.2);
    final beginX = (fillPos * 2 - 1).clamp(-2.0, 2.0);
    final endX = ((fillPos + f) * 2 - 1).clamp(-2.0, 2.0);
    final begin = Alignment(beginX, 0);
    final end = Alignment(endX, 0);
    final gOpacity = _safe01(_glowOpacity(), 0);
    final litA = _safe01(lit, 0.85);
    final unlitA = _safe01(unlit, 0.4);
    final fs = fontSize.isFinite && fontSize > 0 ? fontSize : 18.0;
    final radius = _glowRadius();
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) {
        if (!bounds.isFinite) {
          return LinearGradient(colors: [scheme.foreground, scheme.foreground]).createShader(const Rect.fromLTWH(0, 0, 1, 1));
        }
        return LinearGradient(
          begin: begin,
          end: end,
          colors: [
            scheme.foreground.withValues(alpha: litA),
            scheme.foreground.withValues(alpha: unlitA),
          ],
        ).createShader(bounds);
      },
      child: Text(text, textAlign: TextAlign.left, style: TextStyle(
        fontSize: fs, fontWeight: fontWeight, color: scheme.foreground, height: 1.25,
        shadows: gOpacity > 0.004
            ? [Shadow(color: scheme.foreground.withValues(alpha: gOpacity), blurRadius: radius.clamp(0.0, 32.0))]
            : const [],
      )),
    );
  }
}

class _AttributionBar extends StatelessWidget {
  final LyricsResult result;
  const _AttributionBar({required this.result});
  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final parts = <InlineSpan>[TextSpan(text: result.providerLabel, style: TextStyle(fontSize: 11, color: scheme.mutedForeground))];
    if (result.isCommunity) {
      if (result.uploader != null) {
        parts.add(TextSpan(text: ' · uploaded by ', style: TextStyle(fontSize: 11, color: scheme.mutedForeground)));
        parts.add(TextSpan(text: result.uploader!.username, style: TextStyle(fontSize: 11, color: scheme.primary, decoration: TextDecoration.underline), recognizer: TapGestureRecognizer()..onTap = () => _open(result.uploader!.url)));
      }
      if (result.maker != null) {
        parts.add(TextSpan(text: ' · made by ', style: TextStyle(fontSize: 11, color: scheme.mutedForeground)));
        parts.add(TextSpan(text: result.maker!.username, style: TextStyle(fontSize: 11, color: scheme.primary, decoration: TextDecoration.underline), recognizer: TapGestureRecognizer()..onTap = () => _open(result.maker!.url)));
      }
    }
    if (result.sourceVia != null) {
      parts.add(TextSpan(text: ' · via ${result.sourceVia}', style: TextStyle(fontSize: 11, color: scheme.mutedForeground)));
    }
    return Padding(padding: const EdgeInsets.only(top: 4, bottom: 4), child: Text.rich(TextSpan(children: parts), textAlign: TextAlign.center));
  }
}
