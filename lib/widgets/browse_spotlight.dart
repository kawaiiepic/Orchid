import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../models/addon.dart';
import 'orchid_hover_zoom.dart';
import 'player_artwork_fallback.dart';
import 'orchid_style.dart';

Widget sleeveFallback(String artist, String title, [String? album]) =>
    PlayerArtworkFallback(TrackResult(
      id: '',
      title: title,
      artist: artist,
      album: album,
      sourceId: 'orchid',
      sourceName: 'Orchid',
    ));

/// A bounded glass control. Keep all text above the filtered background.
class BrowseGlass extends StatelessWidget {
  const BrowseGlass(
      {super.key,
      required this.child,
      this.radius = 25,
      this.overArt = false,
      this.tinted = false});

  final Widget child;
  final double radius;
  final bool overArt;
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = !overArt && OrchidStyle.isPaper(context);
    final contrast = MediaQuery.highContrastOf(context);
    final border = BorderRadius.circular(radius);
    final tint = tinted
        ? const Color(0x33101017)
        : overArt
            ? const Color(0x8C101017)
            : scheme.muted.withValues(alpha: .58);
    final content = DecoratedBox(
      decoration: BoxDecoration(
        color: contrast ? (overArt ? OrchidStyle.ink : scheme.muted) : tint,
        borderRadius: border,
        border: Border.all(
          color: (light ? const Color(0xff201232) : const Color(0xffffffff))
              .withValues(alpha: light ? .09 : .19),
          width: .7,
        ),
      ),
      child: child,
    );
    if (OrchidStyle.liquid(context)) {
      return glass.GlassContainer(
        useOwnLayer: true,
        quality: glass.GlassQuality.premium,
        clipBehavior: Clip.antiAlias,
        settings: light
            ? OrchidStyle.libraryGlassSettings
            : OrchidStyle.musicGlassSettings,
        shape: glass.LiquidRoundedSuperellipse(borderRadius: radius),
        child: content,
      );
    }
    if (!overArt || contrast) return content;
    return ClipRRect(
      borderRadius: border,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: content,
      ),
    );
  }
}

/// Album releases retain the full cover. Mixes use the same sleeve twice,
/// with a soft wash behind the label and an uncropped copy on the right.
class BrowseSpotlight extends StatelessWidget {
  const BrowseSpotlight({
    super.key,
    required this.title,
    required this.subtitle,
    required this.cover,
    required this.onTap,
    this.mix = false,
  });

  final String title;
  final String subtitle;
  final Widget cover;
  final VoidCallback onTap;
  final bool mix;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: mix ? 'Play $title' : 'Open $title',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(23),
              child: LayoutBuilder(builder: (context, box) {
                final sleeve = box.maxWidth * .42;
                final art = FittedBox(
                    fit: BoxFit.cover,
                    child:
                        SizedBox.square(dimension: box.maxWidth, child: cover));
                return Stack(fit: StackFit.expand, children: [
                  if (mix)
                    ImageFiltered(
                      imageFilter: ImageFilter.blur(
                          sigmaX: 19, sigmaY: 19, tileMode: TileMode.clamp),
                      child: art,
                    )
                  else
                    OrchidHoverZoom(child: art),
                  DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: mix
                              ? const LinearGradient(
                                  begin: Alignment.bottomLeft,
                                  end: Alignment.topRight,
                                  colors: [
                                      Color(0xEE110D20),
                                      Color(0xA6161024),
                                      Color(0x26161024)
                                    ])
                              : const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  stops: [
                                      .48,
                                      1
                                    ],
                                  colors: [
                                      Color(0x00000000),
                                      Color(0x84000000)
                                    ]))),
                  if (mix) ...[
                    Positioned(
                      right: box.maxWidth * .056,
                      top: (box.maxHeight - sleeve) / 2,
                      child: Transform.rotate(
                        angle: .085,
                        child: Container(
                          width: sleeve,
                          height: sleeve,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: const [
                              BoxShadow(
                                  color: Color(0x66000000),
                                  blurRadius: 22,
                                  offset: Offset(0, 9))
                            ],
                          ),
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: cover),
                        ),
                      ),
                    ),
                    Positioned(
                        left: 18,
                        top: 18,
                        right: sleeve + 29,
                        bottom: 65,
                        child: Align(
                            alignment: Alignment.topLeft,
                            child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.topLeft,
                                child: SizedBox(
                                    width: box.maxWidth - sleeve - 47,
                                    child: _label(large: true))))),
                    const Positioned(
                        left: 17,
                        bottom: 15,
                        child: BrowseGlass(
                            overArt: true,
                            radius: 23,
                            child: SizedBox.square(
                                dimension: 46,
                                child: Icon(CupertinoIcons.play_fill,
                                    size: 21, color: OrchidStyle.musicText)))),
                  ] else
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: BrowseGlass(
                        overArt: true,
                        radius: 17,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(15, 10, 12, 10),
                          child: Row(children: [
                            Expanded(child: _label(large: false)),
                            const SizedBox(width: 8),
                            const Icon(CupertinoIcons.chevron_forward,
                                size: 18, color: OrchidStyle.musicText),
                          ]),
                        ),
                      ),
                    ),
                ]);
              }),
            ),
          ),
        ),
      );

  Widget _label({required bool large}) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              maxLines: large ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: large ? 26 : 19,
                  letterSpacing: -.52,
                  height: 1.06,
                  fontWeight: FontWeight.w700,
                  color: OrchidStyle.musicText,
                  shadows: const [
                    Shadow(color: Color(0x66000000), blurRadius: 8)
                  ])),
          const SizedBox(height: 5),
          Text(subtitle,
              maxLines: large ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 15, height: 1.15, color: Color(0xEFFFFFFF))),
        ],
      );
}
