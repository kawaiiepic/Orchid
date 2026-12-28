import 'dart:math' as math;
import 'orchid_style.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

/// A responsive shelf shared by the radio picker and the empty search view.
class MusicCategoryGrid extends StatelessWidget {
  const MusicCategoryGrid(
      {super.key, required this.labels, required this.onSelect, this.busy});
  final List<String> labels;
  final ValueChanged<String>? onSelect;
  final String? busy;

  static const genres = [
    'Pop',
    'Rock',
    'Hip-Hop',
    'R&B',
    'Electronic',
    'Jazz',
    'Classical',
    'Metal',
    'Country',
    'Latin'
  ];
  static const _colors = [
    Color(0xFFF6558A),
    Color(0xFFE9593A),
    Color(0xFF6592EE),
    Color(0xFF8F6FD0),
    Color(0xFF00B978),
    Color(0xFFDB8A12),
    Color(0xFFB9B400),
    Color(0xFF6A1519),
    Color(0xFFDFB400),
    Color(0xFFEF3A80),
  ];
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, bounds) {
        final columns = ((bounds.maxWidth + 12) / 200).floor().clamp(2, 4);
        final width = (bounds.maxWidth - (columns - 1) * 12) / columns;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (var i = 0; i < labels.length; i++)
            Semantics(
                button: true,
                child: GestureDetector(
                  onTap: onSelect == null ? null : () => onSelect!(labels[i]),
                  child: Container(
                    width: width,
                    height: (width * .60).clamp(98.0, 150.0),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(columns > 2 ? 9 : 11),
                      color: _colors[i % _colors.length],
                    ),
                    child: Stack(children: [
                      Positioned(
                          right: 0,
                          top: 0,
                          bottom: 0,
                          width: width * .62,
                          child: ShaderMask(
                              blendMode: BlendMode.dstIn,
                              shaderCallback: (bounds) => const LinearGradient(
                                      colors: [
                                        Color(0x00FFFFFF),
                                        Color(0xFFFFFFFF)
                                      ],
                                      stops: [
                                        0,
                                        .55
                                      ]).createShader(bounds),
                              child: ClipRect(
                                  child: CustomPaint(
                                      painter: _Sleeve(
                                          i, _colors[i % _colors.length]))))),
                      if (busy == labels[i])
                        const Positioned(
                            top: 12,
                            left: 12,
                            child: OrchidLoadingIndicator(
                                color: Color(0xFFFFFFFF))),
                      Positioned(
                          left: 12,
                          right: 8,
                          bottom: 11,
                          child: Text(labels[i],
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Color(0xFFFFFFFF),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 17.5,
                                  height: 1.1))),
                    ]),
                  ),
                )),
        ]);
      });
}

/// Original geometric art in shades of its tile. No network needed.
class _Sleeve extends CustomPainter {
  const _Sleeve(this.index, this.tint);
  final int index;
  final Color tint;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(math.max(size.width, size.height) / 100);
    const bounds = Rect.fromLTWH(0, 0, 100, 100);
    const center = Offset(50, 50);
    final dark = Color.lerp(this.tint, const Color(0xFF000000), .34)!;
    final light = Color.lerp(this.tint, const Color(0xFF000000), .12)!;
    final tint = Color.lerp(this.tint, const Color(0xFF000000), .55)!;
    final paint = Paint();
    canvas.drawRect(bounds, paint..color = light);
    switch (index % 5) {
      case 0:
        canvas.translate(50, 50);
        for (int i = 0; i < 14; i++) {
          canvas.rotate(math.pi / 7);
          canvas.drawOval(const Rect.fromLTWH(-10, -47, 20, 48),
              paint..color = i.isEven ? tint : light);
        }
        canvas.drawCircle(Offset.zero, 12, paint..color = dark);
      case 1:
        for (int i = 0; i < 13; i++) {
          canvas.drawCircle(Offset(25 + i * 3, 52 - i * 2), 51 - i * 3,
              paint..color = i % 2 == 0 ? tint : dark);
        }
        canvas.drawCircle(const Offset(61, 28), 6, paint..color = light);
      case 2:
        for (int i = 0; i < 17; i++) {
          final path = Path()
            ..moveTo(-4, 10 + i * 6)
            ..cubicTo(32, 56 + i * 4, 65, -40 + i * 6, 105, 8 + i * 6);
          canvas.drawPath(
              path,
              paint
                ..color = i.isEven ? light : tint
                ..style = PaintingStyle.stroke
                ..strokeWidth = 3);
        }
      case 3:
        canvas.drawCircle(center, 45, paint..color = dark);
        for (int i = 0; i < 10; i++) {
          canvas.drawCircle(
              center,
              42 - i * 2.7,
              paint
                ..color = tint
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.1);
        }
        canvas.drawCircle(
            center,
            13,
            paint
              ..color = light
              ..style = PaintingStyle.fill);
        canvas.drawCircle(center, 3, paint..color = dark);
      default:
        // Overlapping quarter discs.
        for (int i = 0; i < 16; i++) {
          final x = (i % 4) * 25.0, y = (i ~/ 4) * 25.0;
          final rect = Rect.fromLTWH(x, y, 25, 25);
          canvas.drawRect(rect, paint..color = i % 3 == 0 ? tint : dark);
          canvas.drawArc(
              Rect.fromCircle(
                  center: i.isEven ? rect.topLeft : rect.bottomRight,
                  radius: 25),
              i.isEven ? 0 : math.pi,
              math.pi / 2,
              true,
              paint..color = i % 3 == 0 ? light : tint);
        }
    }
  }

  @override
  bool shouldRepaint(_Sleeve old) => old.index != index || old.tint != tint;
}
