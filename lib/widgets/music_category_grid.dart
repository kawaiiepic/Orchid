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
    Color(0xFFD92A65),
    Color(0xFF41375F),
    Color(0xFFD75523),
    Color(0xFF71469D),
    Color(0xFF186A93),
    Color(0xFFAC3B47),
    Color(0xFF416F65),
    Color(0xFF353641),
    Color(0xFFA15926),
    Color(0xFFCB3065),
  ];
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, bounds) {
        final columns = ((bounds.maxWidth + 12) / 180).floor().clamp(2, 5);
        final width = (bounds.maxWidth - (columns - 1) * 12) / columns;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (var i = 0; i < labels.length; i++)
            Semantics(
                button: true,
                child: GestureDetector(
                  onTap: onSelect == null ? null : () => onSelect!(labels[i]),
                  child: Container(
                    width: width,
                    height: (width * .62).clamp(98.0, 158.0),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(17),
                      gradient: LinearGradient(
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                          colors: [
                            _colors[i % _colors.length],
                            Color.lerp(_colors[i % _colors.length],
                                const Color(0xFF180A31), .5)!
                          ]),
                    ),
                    child: Stack(children: [
                      Positioned(
                          right: -width * .08,
                          bottom: -width * .06,
                          child: Transform.rotate(
                              angle: .28,
                              child: Container(
                                width: width * .52,
                                height: width * .52,
                                decoration: BoxDecoration(boxShadow: const [
                                  BoxShadow(
                                      color: Color(0x55000000),
                                      blurRadius: 12,
                                      offset: Offset(-3, 5))
                                ], borderRadius: BorderRadius.circular(8)),
                                child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: CustomPaint(
                                        painter: _Sleeve(
                                            i, _colors[i % _colors.length]))),
                              ))),
                      if (busy == labels[i])
                        const Positioned(
                            bottom: 12,
                            left: 12,
                            child: OrchidLoadingIndicator(
                                color: Color(0xFFFFFFFF))),
                      Positioned(
                          left: 13,
                          right: 8,
                          top: 13,
                          child: Text(labels[i],
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Color(0xFFFFFFFF),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 19,
                                  height: 1.1))),
                    ]),
                  ),
                )),
        ]);
      });
}

/// Original geometric record sleeves. No network needed to browse stations.
class _Sleeve extends CustomPainter {
  const _Sleeve(this.index, this.tint);
  final int index;
  final Color tint;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    const bounds = Rect.fromLTWH(0, 0, 100, 100);
    const center = Offset(50, 50);
    const dark = Color(0xFF18122B);
    const light = Color(0xFFFFEDC6);
    final paint = Paint();
    canvas.drawRect(bounds, paint..color = index.isEven ? dark : light);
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
        for (int i = 0; i < 16; i++) {
          final x = (i % 4) * 25.0, y = (i ~/ 4) * 25.0;
          canvas.drawArc(
              Rect.fromLTWH(x - 12.5, y - 12.5, 50, 50),
              (i % 3) * math.pi / 2,
              math.pi / 2,
              true,
              paint..color = i.isEven ? tint : light);
        }
    }
  }

  @override
  bool shouldRepaint(_Sleeve old) => old.index != index || old.tint != tint;
}
