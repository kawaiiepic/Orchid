import 'dart:ui' show ImageFilter, TileMode;

import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'baked_blur.dart';
import 'orchid_hover_zoom.dart';
import 'orchid_style.dart';

/// Tall Home card: a caption above square artwork, whose colours continue
/// into the footer that carries the title.
class TopPickCard extends StatelessWidget {
  const TopPickCard({
    super.key,
    required this.caption,
    required this.title,
    required this.subtitle,
    required this.cover,
    required this.width,
    required this.onTap,
    this.plays = false,
  });

  final String caption;
  final String title;
  final String subtitle;
  final Widget cover;
  final double width;
  final VoidCallback onTap;

  /// Whether tapping starts playback rather than opening a page.
  final bool plays;

  static double heightFor(double width) => 26 + width * 1.32;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: plays ? 'Play $title' : 'Open $title',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(
              width: width,
              height: heightFor(width),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 26,
                    child: Text(caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15,
                            color:
                                Theme.of(context).colorScheme.mutedForeground)),
                  ),
                  Expanded(
                    child: OrchidHoverBrighten(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Column(children: [
                          SizedBox.square(dimension: width, child: cover),
                          Expanded(child: _footer()),
                        ]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _footer() => ClipRect(
        child: Stack(fit: StackFit.expand, children: [
          BakedBlur(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(
                  sigmaX: 30, sigmaY: 30, tileMode: TileMode.clamp),
              child: FittedBox(
                fit: BoxFit.cover,
                alignment: Alignment.bottomCenter,
                child: SizedBox.square(dimension: width, child: cover),
              ),
            ),
          ),
          const ColoredBox(color: Color(0x66000000)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: OrchidStyle.musicText)),
                Text(subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 13,
                        height: 1.2,
                        color: Color(0xE6FFFFFF))),
              ],
            ),
          ),
        ]),
      );
}
