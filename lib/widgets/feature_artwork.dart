import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'orchid_style.dart';

enum FeatureArt { replay, mix, favorites, broadcast, lyrics, profile }

/// Artwork is drawn at the size of its sleeve. All paths are static, so
/// scrolling over the surface can reuse the rasterized layer.
class FeatureArtwork extends StatelessWidget {
  const FeatureArtwork(this.art,
      {super.key, required this.child, this.radius = 26});
  final FeatureArt art;
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(children: [
          Positioned.fill(
              child: RepaintBoundary(
                  child: CustomPaint(painter: _SleevePainter(art)))),
          const Positioned.fill(
              child: DecoratedBox(
                  decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              Color(0x77070419),
              Color(0x48070419),
              Color(0x00070419)
            ], stops: [
              0,
              .5,
              .88
            ]),
          ))),
          child,
        ]),
      );
}

class MusicFeatureHeader extends StatelessWidget {
  const MusicFeatureHeader(
      {super.key,
      required this.art,
      required this.title,
      required this.label,
      this.onPlay,
      this.busy = false});
  final FeatureArt art;
  final String title, label;
  final VoidCallback? onPlay;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 850;
    return FeatureArtwork(art,
        child: Container(
          constraints: BoxConstraints(minHeight: compact ? 176 : 205),
          width: double.infinity,
          alignment: Alignment.bottomLeft,
          padding: EdgeInsets.all(compact ? 20 : 26),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label.toUpperCase(),
                    style: const TextStyle(
                        color: Color(0xEFFFFFFF),
                        fontSize: 12,
                        letterSpacing: 1.45,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 5),
                ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: compact ? 220 : 550),
                    child: Text(title,
                        style: TextStyle(
                            color: const Color(0xFFFFFFFF),
                            fontSize: compact
                                ? (MediaQuery.sizeOf(context).width < 350
                                    ? 32
                                    : 36)
                                : 46,
                            height: 1.03,
                            letterSpacing: -1.35,
                            fontWeight: FontWeight.w800,
                            shadows: const [
                              Shadow(color: Color(0x480A0319), blurRadius: 14)
                            ]))),
                if (onPlay != null || busy) ...[
                  const SizedBox(height: 16),
                  Semantics(
                      button: true,
                      label: 'Play $title',
                      child: glass.GlassButton.custom(
                        onTap: onPlay ?? () {},
                        enabled: !busy,
                        useOwnLayer: true,
                        quality: glass.GlassQuality.premium,
                        settings: const glass.LiquidGlassSettings(
                            glassColor: Color(0x8AFFFFFF),
                            thickness: 16,
                            blur: 16,
                            lightIntensity: .6),
                        shape: const glass.LiquidRoundedSuperellipse(
                            borderRadius: 24),
                        style: glass.GlassButtonStyle.prominent,
                        height: 44,
                        child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 21),
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              if (busy)
                                const OrchidLoadingIndicator(
                                    color: OrchidStyle.libraryLabel)
                              else
                                const Icon(CupertinoIcons.play_fill,
                                    size: 16, color: OrchidStyle.libraryLabel),
                              const SizedBox(width: 7),
                              Text(busy ? 'Starting…' : 'Play',
                                  style: const TextStyle(
                                      color: OrchidStyle.libraryLabel,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600))
                            ])),
                      )),
                ]
              ]),
        ));
  }
}

class _SleevePainter extends CustomPainter {
  const _SleevePainter(this.art);
  final FeatureArt art;
  static const _inks = [
    [
      Color(0xFF1F1458),
      Color(0xFF8543C8),
      Color(0xFFF26894),
      Color(0xFFFFD9A6)
    ],
    [
      Color(0xFF11265B),
      Color(0xFF4541BB),
      Color(0xFF3BCBC9),
      Color(0xFFBDFFFF)
    ],
    [
      Color(0xFF521133),
      Color(0xFFBF2549),
      Color(0xFFF58D46),
      Color(0xFFFFDD9A)
    ],
    [
      Color(0xFF211044),
      Color(0xFF6615B9),
      Color(0xFFDD3BBD),
      Color(0xFFFFB5B9)
    ],
    [
      Color(0xFF101D34),
      Color(0xFF35336F),
      Color(0xFFB56D96),
      Color(0xFFEDD8DC)
    ],
    [
      Color(0xFF201043),
      Color(0xFF6031A7),
      Color(0xFFC253A1),
      Color(0xFFFDD3D6)
    ],
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final p = _inks[art.index];
    final brush = Paint();
    final w = size.width, h = size.height;
    canvas.drawRect(
        rect,
        brush
          ..shader = LinearGradient(
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
              colors: p,
              stops: const [0, .48, .84, 1]).createShader(rect));
    canvas.drawRect(
        rect,
        brush
          ..shader = RadialGradient(
              center: const Alignment(.2, -.7),
              radius: 1.15,
              colors: [
                p[2].withValues(alpha: .7),
                p[1].withValues(alpha: 0)
              ]).createShader(rect));
    brush.shader = null;
    final c = Offset(w - h * .37, h * .43);
    if (art == FeatureArt.favorites) {
      canvas.translate(c.dx, c.dy);
      canvas.rotate(-.32);
      final r = h * .74;
      final disc = Rect.fromCircle(center: Offset.zero, radius: r);
      canvas.drawCircle(
          Offset.zero,
          r,
          brush
            ..shader = SweepGradient(
                    colors: [p[0], p[1], p[3], p[1], p[0], p[1], p[2], p[0]])
                .createShader(disc));
      brush
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeWidth = .85;
      for (var i = 0; i < 64; i++) {
        canvas.drawCircle(
            Offset.zero,
            r * (.37 + .0096 * i),
            brush
              ..color = i % 5 == 0
                  ? const Color(0x6FFFFFFF)
                  : const Color(0x57090023));
      }
      canvas.drawCircle(
          Offset.zero,
          r * .35,
          brush
            ..style = PaintingStyle.fill
            ..color = p[3]);
      canvas.drawCircle(Offset.zero, r * .06, brush..color = p[0]);
      return;
    }
    if (art == FeatureArt.mix || art == FeatureArt.lyrics) {
      brush
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      for (var i = 0; i < 48; i++) {
        final t = i / 47;
        final path = Path()
          ..moveTo(-10, h * (.4 + t * .7))
          ..cubicTo(.28 * w, h * (1.2 - t * .7), w - h * .84, h * (-.8 + t * 2),
              w + 10, h * (.82 - t * .85));
        canvas.drawPath(
            path,
            brush
              ..color = Color.lerp(p[1], p[3], t)!
                  .withValues(alpha: art == FeatureArt.lyrics ? .17 : .72));
      }
      return;
    }
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-.54);
    for (var i = 0; i < 36; i++) {
      final t = i / 35;
      final r = h * (.105 + .024 * i);
      final oval = Rect.fromCenter(
          center: Offset(-h * t * .18, 0),
          width: r * 2.35,
          height: r * (art == FeatureArt.broadcast ? 2 : 1.32));
      brush
        ..style = PaintingStyle.stroke
        ..strokeWidth =
            art == FeatureArt.broadcast ? (i % 5 == 0 ? 5 : 1.1) : h * .017
        ..shader = SweepGradient(
            transform: GradientRotation(t * 2),
            colors: [p[3], p[1], p[0], p[2], p[3]]).createShader(oval);
      canvas.drawOval(oval, brush);
      if (art != FeatureArt.broadcast) canvas.rotate(.023);
    }
    if (art == FeatureArt.broadcast) {
      canvas.drawCircle(
          Offset.zero,
          h * .055,
          brush
            ..shader = null
            ..style = PaintingStyle.fill
            ..color = p[3]);
    }
  }

  @override
  bool shouldRepaint(_SleevePainter old) => old.art != art;
}
