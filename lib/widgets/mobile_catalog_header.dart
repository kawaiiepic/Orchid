import 'dart:ui' show ImageFilter, TileMode;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'artist_artwork.dart';
import 'orchid_style.dart';
import 'orchid_hover_menu.dart';

/// Album art supplies the wash, while the white scrim keeps every track legible.
class AlbumPaper extends StatelessWidget {
  const AlbumPaper({super.key, required this.artwork, required this.child});
  final String? artwork;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        if (artwork?.startsWith('https://') == true)
          IgnorePointer(
              child: RepaintBoundary(
                  child: ClipRect(
                      child: ImageFiltered(
            imageFilter: ImageFilter.blur(
                sigmaX: 64, sigmaY: 64, tileMode: TileMode.clamp),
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
              colors: [
                Theme.of(context).colorScheme.background.withValues(alpha: .65),
                Theme.of(context).colorScheme.background.withValues(alpha: .87),
              ]),
        ))),
        child,
      ]);
}

class CatalogToolbar extends StatelessWidget {
  const CatalogToolbar(
      {super.key, required this.child, required this.actions, this.onShare});
  final Widget child;
  final List<OrchidHoverAction> actions;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final light = OrchidStyle.isPaper(context);
    final color = Theme.of(context).colorScheme.foreground;
    return Stack(fit: StackFit.expand, children: [
      child,
      Positioned(
        top: MediaQuery.paddingOf(context).top + 6,
        right: 16,
        child: glass.GlassContainer(
          settings: light
              ? OrchidStyle.libraryGlassSettings
              : OrchidStyle.musicGlassSettings,
          useOwnLayer: true,
          quality: glass.GlassQuality.premium,
          shape: const glass.LiquidRoundedSuperellipse(borderRadius: 24),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (onShare != null)
              Semantics(
                  button: true,
                  label: 'Share album',
                  child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onShare,
                      child: SizedBox.square(
                          dimension: 48,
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
                      dimension: 48,
                      child: Icon(CupertinoIcons.ellipsis,
                          size: 22, color: color)),
                )),
          ]),
        ),
      ),
    ]);
  }
}

class CatalogGlassAction extends StatelessWidget {
  const CatalogGlassAction(this.icon, this.label, this.action, {super.key});

  final IconData icon;
  final String label;
  final VoidCallback? action;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        button: true,
        enabled: action != null,
        child: IgnorePointer(
          ignoring: action == null,
          child: Opacity(
            opacity: action == null ? .45 : 1,
            child: glass.GlassButton(
              width: 50,
              height: 50,
              icon: Icon(icon,
                  size: 21, color: Theme.of(context).colorScheme.foreground),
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
      this.discography});

  final String artist;
  final String? artwork;
  final Widget follow;
  final VoidCallback? play;
  final VoidCallback? radio;
  final VoidCallback? discography;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final height = (size.width * .88).clamp(245.0, 440.0);
    return Column(children: [
      SizedBox(
        height: height,
        child: OverflowBox(
          minWidth: size.width,
          maxWidth: size.width,
          child: Stack(fit: StackFit.expand, children: [
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFFFFFFF),
                  Color(0xFFFFFFFF),
                  Color(0x00FFFFFF)
                ],
                stops: [0, .56, 1],
              ).createShader(bounds),
              child: ArtistArtwork(
                  artist: artist,
                  size: size.width,
                  radius: 0,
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
                          fontSize: 35,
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
      const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        follow,
        const SizedBox(width: 14),
        CatalogGlassAction(CupertinoIcons.play_fill, 'Play artist', play),
        const SizedBox(width: 14),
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
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x49000000),
                  blurRadius: 22,
                  offset: Offset(0, 9))
            ],
          ),
          child: cover,
        ),
        const SizedBox(height: 18),
        Text(title,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: Theme.of(context).colorScheme.foreground,
                fontSize: 24,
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
                            fontSize: 19, color: Theme.of(context).colorScheme.foreground))),
              )),
        if (metadata.isNotEmpty)
          Text(metadata,
              style: TextStyle(
                  fontSize: 14, color: Theme.of(context).colorScheme.mutedForeground)),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          CatalogGlassAction(CupertinoIcons.shuffle, 'Shuffle album', shuffle),
          const SizedBox(width: 12),
          Flexible(
              child: Semantics(
            button: true,
            enabled: play != null,
            child: GestureDetector(
              onTap: play,
              child: Container(
                height: 50,
                width: 146,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(25),
                  color: play == null
                      ? Theme.of(context).colorScheme.mutedForeground
                      : Theme.of(context).colorScheme.foreground,
                ),
                child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(CupertinoIcons.play_fill,
                          size: 16, color: Theme.of(context).colorScheme.background),
                      const SizedBox(width: 6),
                      Text('Play',
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.background,
                              fontWeight: FontWeight.w700,
                              fontSize: 17)),
                    ]),
              ),
            ),
          )),
          const SizedBox(width: 12),
          trailing ??
              CatalogGlassAction(
                  LucideIcons.listPlus, 'Add album to queue', enqueue),
        ]),
      ]);
}
