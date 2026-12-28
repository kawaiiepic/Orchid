import 'dart:ui' show ImageFilter;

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

/// Album releases retain the full cover behind a glass caption.
class BrowseSpotlight extends StatelessWidget {
  const BrowseSpotlight({
    super.key,
    required this.title,
    required this.subtitle,
    required this.cover,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final Widget cover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Open $title',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: LayoutBuilder(
                builder: (context, box) =>
                    Stack(fit: StackFit.expand, children: [
                  OrchidHoverZoom(
                      child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox.square(
                              dimension: box.maxWidth, child: cover))),
                  const DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: [.48, 1],
                              colors: [Color(0x00000000), Color(0x84000000)]))),
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 10,
                    child: BrowseGlass(
                      overArt: true,
                      radius: 14,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(15, 10, 12, 10),
                        child: Row(children: [
                          Expanded(child: _label()),
                          const SizedBox(width: 8),
                          const Icon(CupertinoIcons.chevron_forward,
                              size: 18, color: OrchidStyle.musicText),
                        ]),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _label() => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 19,
                  letterSpacing: -.52,
                  height: 1.06,
                  fontWeight: FontWeight.w700,
                  color: OrchidStyle.musicText,
                  shadows: [Shadow(color: Color(0x66000000), blurRadius: 8)])),
          const SizedBox(height: 5),
          Text(subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 15, height: 1.15, color: Color(0xEFFFFFFF))),
        ],
      );
}
