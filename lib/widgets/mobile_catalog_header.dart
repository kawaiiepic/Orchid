import 'dart:ui' show ImageFilter, TileMode;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'artist_artwork.dart';
import 'catalog_surfaces.dart';
import 'baked_blur.dart';
import 'glass_pill.dart';
import 'orchid_adaptive_controls.dart';
import 'orchid_style.dart';
import 'orchid_hover_menu.dart';

/// Fade the sleeve into the current surface behind the track list.
class AlbumPaper extends StatelessWidget {
  const AlbumPaper({super.key, required this.artwork, required this.child});
  final String? artwork;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        if (!MediaQuery.highContrastOf(context) &&
            artwork?.startsWith('https://') == true)
          IgnorePointer(
              child: BakedBlur(
                  child: ClipRect(
                      child: ImageFiltered(
            imageFilter: ImageFilter.blur(
                sigmaX: MediaQuery.sizeOf(context).width >= 850 ? 130 : 60,
                sigmaY: MediaQuery.sizeOf(context).width >= 850 ? 130 : 60,
                tileMode: TileMode.clamp),
            child: Image.network(artwork!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.expand()),
          )))),
        IgnorePointer(
            child: DecoratedBox(
                decoration: BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [
                0,
                .47,
                .93
              ],
              colors: [
                Theme.of(context).colorScheme.background.withValues(alpha: .43),
                Theme.of(context).colorScheme.background.withValues(alpha: .77),
                Theme.of(context).colorScheme.background,
              ]),
        ))),
        child,
      ]);
}

class CatalogToolbar extends StatelessWidget {
  const CatalogToolbar(
      {super.key, required this.child, required this.actions, this.onShare,
      this.shareLabel = 'Share album', this.find});
  final Widget child;
  final List<OrchidHoverAction> actions;
  final VoidCallback? onShare;
  final String shareLabel;

  /// Search field beside the buttons, for wide windows.
  final Widget? find;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 850;
    final color = Theme.of(context).colorScheme.foreground;
    return Stack(fit: StackFit.expand, children: [
      child,
      Positioned(
        top: MediaQuery.paddingOf(context).top + 6,
        right: wide ? 24 : 16,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          GlassPill(children: [
            if (onShare != null)
              Semantics(
                  button: true,
                  label: shareLabel,
                  child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onShare,
                      child: SizedBox.square(
                          dimension: 44,
                          child: Icon(CupertinoIcons.share,
                              size: 21, color: color)))),
            Semantics(
                button: true,
                label: 'More options',
                child: OrchidHoverMenu(
                  openOnTap: true,
                  showHoverButton: false,
                  actions: actions,
                  child: SizedBox.square(
                      dimension: 44,
                      child: Icon(CupertinoIcons.ellipsis,
                          size: 22, color: color)),
                )),
          ]),
          if (find != null) ...[const SizedBox(width: 10), find!],
        ]),
      ),
    ]);
  }
}

class CatalogGlassAction extends StatelessWidget {
  const CatalogGlassAction(this.icon, this.label, this.action,
      {super.key, this.size = 50, this.passive = false});

  final double size;

  /// A plain face for a menu that handles the tap itself.
  final bool passive;

  final IconData icon;
  final String label;
  final VoidCallback? action;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        button: true,
        enabled: passive || action != null,
        child: IgnorePointer(
          ignoring: !passive && action == null,
          child: Opacity(
            opacity: !passive && action == null ? .45 : 1,
            child: passive || !OrchidStyle.liquid(context)
                ? GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: action,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.muted,
                          shape: BoxShape.circle),
                      child: SizedBox.square(
                        dimension: size,
                        child: Center(
                            child: Icon(icon,
                                size: size * .42,
                                color:
                                    Theme.of(context).colorScheme.foreground)),
                      ),
                    ),
                  )
                : glass.GlassButton(
                    width: size,
                    height: size,
                    stretch: MediaQuery.disableAnimationsOf(context) ? 0 : .18,
                    icon: Icon(icon,
                        size: size * .42,
                        color: Theme.of(context).colorScheme.foreground),
                    onTap: action ?? () {},
                    useOwnLayer: true,
                    settings: OrchidStyle.isPaper(context)
                        ? OrchidStyle.libraryGlassSettings
                        : OrchidStyle.musicGlassSettings,
                    quality: glass.GlassQuality.premium,
                    shape: const glass.LiquidOval(),
                    style: glass.GlassButtonStyle.filled,
                  ),
          ),
        ),
      );
}

class MobileArtistHeader extends StatelessWidget {
  const MobileArtistHeader(
      {super.key,
      required this.artist,
      this.artwork,
      required this.follow,
      required this.play,
      required this.radio,
      this.discography,
      this.caption = '',
      this.bleed = 18});

  final String artist;
  final String? artwork;
  final Widget follow;
  final VoidCallback? play;
  final VoidCallback? radio;
  final VoidCallback? discography;

  /// Genres and listener count shown beneath the name.
  final String caption;

  /// Horizontal page padding the photo extends across.
  final double bleed;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;
    return LayoutBuilder(
        builder: (context, bounds) =>
            _content(context, bounds.maxWidth + bleed * 2, wide));
  }

  Widget _content(BuildContext context, double width, bool wide) {
    final height = wide
        ? (width * .46).clamp(300.0, 470.0)
        : (width * .94).clamp(245.0, 440.0);
    return Column(children: [
      SizedBox(
        height: height,
        child: OverflowBox(
          minWidth: width,
          maxWidth: width,
          child: Stack(fit: StackFit.expand, children: [
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: const [
                  Color(0xFFFFFFFF),
                  Color(0xFFFFFFFF),
                  Color(0x00FFFFFF)
                ],
                stops: [0, wide ? .46 : .56, wide ? .9 : 1],
              ).createShader(bounds),
              child: ArtistArtwork(
                  artist: artist,
                  size: width,
                  radius: 0,
                  alignment: const Alignment(0, -.45),
                  fallbackUrl: artwork),
            ),
            const DecoratedBox(
                decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x40000000),
                    Color(0x00000000),
                    Color(0x00000000)
                  ],
                  stops: [
                    0,
                    .45,
                    1
                  ]),
            )),
            Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Text(artist,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: wide ? 46 : 35,
                          height: 1.05,
                          fontWeight: FontWeight.w700,
                          shadows: OrchidStyle.isPaper(context)
                              ? null
                              : const [
                                  Shadow(
                                      blurRadius: 18, color: Color(0x99000000))
                                ],
                          letterSpacing: -1,
                          color: Theme.of(context).colorScheme.foreground)),
                )),
          ]),
        ),
      ),
      if (caption.isNotEmpty)
        Text(caption,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.mutedForeground)),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        follow,
        const SizedBox(width: 20),
        CatalogPlayButton(play: play, round: true),
        const SizedBox(width: 20),
        if (discography != null)
          CatalogGlassAction(
              CupertinoIcons.music_albums, 'View full discography', discography)
        else
          CatalogGlassAction(LucideIcons.radio, 'Play artist radio', radio),
      ]),
    ]);
  }
}

class MobileAlbumHeader extends StatelessWidget {
  const MobileAlbumHeader(
      {super.key,
      required this.cover,
      required this.title,
      required this.artist,
      required this.openArtist,
      required this.metadata,
      required this.play,
      required this.shuffle,
      required this.enqueue,
      this.trailing});

  final Widget cover;
  final String title, artist, metadata;
  final VoidCallback? openArtist;
  final VoidCallback? play, shuffle, enqueue;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Column(children: [
        LayoutBuilder(builder: (context, bounds) {
          final height = MediaQuery.sizeOf(context).height;
          final edge = (bounds.maxWidth * .76)
              .clamp(0.0, (height * .37).clamp(170.0, 324.0));
          return Center(
              child: CatalogSleeve(
                  radius: 17,
                  child: SizedBox.square(dimension: edge, child: cover)));
        }),
        const SizedBox(height: 18),
        Text(title,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: Theme.of(context).colorScheme.foreground,
                fontSize: 27,
                fontWeight: FontWeight.w700,
                height: 1.1,
                letterSpacing: -.45)),
        if (artist.isNotEmpty)
          Semantics(
              button: openArtist != null,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: openArtist,
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(artist,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w500,
                            color: openArtist == null
                                ? Theme.of(context).colorScheme.foreground
                                : Theme.of(context).colorScheme.primary))),
              )),
        if (artist.isEmpty && metadata.isNotEmpty) const SizedBox(height: 7),
        if (metadata.isNotEmpty)
          Text(metadata,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14,
                  color: Theme.of(context).colorScheme.mutedForeground)),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          CatalogGlassAction(CupertinoIcons.shuffle, 'Shuffle album', shuffle),
          const SizedBox(width: 12),
          Flexible(child: CatalogPlayButton(play: play)),
          const SizedBox(width: 12),
          trailing ??
              CatalogGlassAction(
                  LucideIcons.listPlus, 'Add album to queue', enqueue),
        ]),
      ]);
}

/// Reuse one responsive play target for album, playlist and artist pages.
class CatalogPlayButton extends StatelessWidget {
  const CatalogPlayButton({super.key, required this.play, this.round = false});
  final VoidCallback? play;

  /// Large circular button used beneath an artist's photo.
  final bool round;

  @override
  Widget build(BuildContext context) {
    if (round) return _round(context);
    const content = Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(CupertinoIcons.play_fill, size: 17),
          SizedBox(width: 7),
          Text('Play',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ]);
    if (!OrchidStyle.liquid(context)) {
      return OrchidAdaptiveControls.button(
          onPressed: play,
          prominent: true,
          child: const SizedBox(width: 90, child: Center(child: content)));
    }
    return glass.GlassButton.custom(
      onTap: play ?? () {},
      enabled: play != null,
      width: 150,
      height: 50,
      useOwnLayer: true,
      settings: OrchidStyle.actionGlassFor(context),
      quality: glass.GlassQuality.premium,
      shape: const glass.LiquidRoundedSuperellipse(borderRadius: 25),
      style: glass.GlassButtonStyle.filled,
      stretch: MediaQuery.disableAnimationsOf(context) ? 0 : .16,
      child: DefaultTextStyle.merge(
          style: TextStyle(color: OrchidStyle.onPill(context)),
          child: IconTheme.merge(
              data: IconThemeData(color: OrchidStyle.onPill(context)),
              child: content)),
    );
  }

  Widget _round(BuildContext context) {
    final icon = Padding(
        padding: const EdgeInsets.only(left: 3),
        child: Icon(CupertinoIcons.play_fill,
            size: 28, color: OrchidStyle.onPill(context)));
    return Semantics(
      button: true,
      label: 'Play',
      enabled: play != null,
      child: Opacity(
        opacity: play == null ? .45 : 1,
        child: OrchidStyle.liquid(context)
            ? glass.GlassButton.custom(
                onTap: play ?? () {},
                enabled: play != null,
                width: 68,
                height: 68,
                useOwnLayer: true,
                settings: OrchidStyle.actionGlassFor(context),
                quality: glass.GlassQuality.premium,
                shape: const glass.LiquidOval(),
                style: glass.GlassButtonStyle.filled,
                stretch: MediaQuery.disableAnimationsOf(context) ? 0 : .16,
                child: Center(child: icon))
            : MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: play,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: OrchidStyle.pill(context),
                        shape: BoxShape.circle),
                    child: SizedBox.square(
                        dimension: 68, child: Center(child: icon)),
                  ),
                )),
      ),
    );
  }
}
