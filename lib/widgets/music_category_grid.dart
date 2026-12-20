import 'package:shadcn_flutter/shadcn_flutter.dart';

/// A two-column shelf shared by the radio picker and the empty search view.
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
  static const _icons = [
    LucideIcons.micVocal,
    LucideIcons.guitar,
    LucideIcons.disc3,
    LucideIcons.headphones,
    LucideIcons.audioLines,
    LucideIcons.piano,
    LucideIcons.music4,
    LucideIcons.drum,
    LucideIcons.radio,
    LucideIcons.music2
  ];

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, bounds) {
        final columns = bounds.maxWidth >= 520 ? 3 : 2;
        final width = (bounds.maxWidth - (columns - 1) * 12) / columns;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (var i = 0; i < labels.length; i++)
            Semantics(
                button: true,
                child: GestureDetector(
                  onTap: onSelect == null ? null : () => onSelect!(labels[i]),
                  child: Container(
                    width: width,
                    height: width * .68,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(11),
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
                          right: -10,
                          top: -8,
                          child: Transform.rotate(
                              angle: -.22,
                              child: Icon(_icons[i % _icons.length],
                                  size: width * .54,
                                  color: const Color(0x44FFFFFF)))),
                      if (busy == labels[i])
                        const Positioned(
                            top: 12,
                            left: 12,
                            child: Icon(LucideIcons.loader,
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
                                  fontWeight: FontWeight.w700,
                                  fontSize: 19,
                                  height: 1.1))),
                    ]),
                  ),
                )),
        ]);
      });
}
