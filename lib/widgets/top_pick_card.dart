import 'dart:ui' show ImageFilter, TileMode;

import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'baked_blur.dart';
import 'orchid_hover_zoom.dart';
import 'orchid_style.dart';

/// Tall Home card: artwork whose colours continue into the footer, which
/// carries the caption, title and artists.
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

  static double heightFor(double width) => width * 1.333;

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
              child: OrchidHoverBrighten(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(fit: StackFit.expand, children: [
                    _wash(),
                    Align(
                      alignment: Alignment.topCenter,
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (bounds) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
                          stops: [.72, 1],
                        ).createShader(bounds),
                        child: SizedBox.square(dimension: width, child: cover),
                      ),
                    ),
                    const DecoratedBox(
                        decoration: BoxDecoration(
                            gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                stops: [
                          .52,
                          1
                        ],
                                colors: [
                          Color(0x00000000),
                          Color(0x73000000)
                        ]))),
                    Positioned(
                        left: 14, right: 14, bottom: 14, child: _label()),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _wash() => BakedBlur(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(
              sigmaX: 30, sigmaY: 30, tileMode: TileMode.clamp),
          child: FittedBox(
            fit: BoxFit.cover,
            alignment: Alignment.bottomCenter,
            child: SizedBox.square(dimension: width, child: cover),
          ),
        ),
      );

  Widget _label() => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: Color(0xCCFFFFFF))),
          const SizedBox(height: 2),
          Text(title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 15.5,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: OrchidStyle.musicText)),
          Text(subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 14, height: 1.25, color: Color(0xF2FFFFFF))),
        ],
      );
}
