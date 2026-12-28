import 'playback_source.dart';
import 'player_glass.dart';
import 'download_status.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:cupertino_ui/cupertino_ui.dart' as ios;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

import '../screens/full_player_screen.dart';
import '../screens/music_detail_pages.dart';
import '../models/addon.dart';
import '../services/player_service.dart';
import '../services/music_library.dart';
import 'orchid_style.dart';
import 'queue_sheet.dart';
import 'content_drawer.dart';
import 'player_artwork_fallback.dart';
import 'audio_connect_sheet.dart';
import 'desktop_side_panel.dart';
import 'song_context_menu.dart';

class MiniPlayerBar extends StatelessWidget {
  final PlayerService player;
  final MusicLibrary? library;

  const MiniPlayerBar({super.key, required this.player, this.library});

  void _openFull(BuildContext context) {
    if (player.current == null) return;
    showFullScreenPlayer(
      context,
      (_) => FullPlayerScreen(player: player, library: library),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final track = player.current;
        if (track == null) return const SizedBox.shrink();

        final compact = MediaQuery.sizeOf(context).width < 610;
        final nativeIOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

        return Padding(
          padding: EdgeInsets.fromLTRB(10, OrchidStyle.compact(context,6), 10, OrchidStyle.compact(context,5)),
          child: PlayerGlass(
            settings: OrchidStyle.isPaper(context) ? OrchidStyle.libraryGlassSettings : OrchidStyle.musicGlassSettings,
            radius: 18,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: OrchidStyle.compact(context,10)),
              child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openFull(context),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox.square(dimension: OrchidStyle.compact(context,44),
                          child: PlayerArtwork(player.addonService.downloads, track)),
                      ),
                      SizedBox(width: OrchidStyle.compact(context,12)),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(track.title, maxLines: 1,
                              overflow: TextOverflow.ellipsis).semiBold(),
                            Text(
                              [track.artist, if (!player.resolving && player.qualityLabel != null) player.qualityLabel!].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ).small().muted(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!compact) IconButton.ghost(
                onPressed: () => player.playPrevious(),
                icon: const Icon(LucideIcons.skipBack, size: 18),
              ),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: OrchidStyle.pill(context),
                  shape: BoxShape.circle,
                ),
                child: player.playbackLoading
                  ? Center(child: OrchidLoadingIndicator(color: OrchidStyle.onPill(context)))
                  : nativeIOS
                  ? ios.CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: () => player.togglePlayPause(),
                      child: Icon(player.player.playing
                        ? ios.CupertinoIcons.pause_fill : ios.CupertinoIcons.play_fill,
                        color: OrchidStyle.onPill(context), size: 21),
                    )
                  : IconButton.ghost(
                      onPressed: () => player.togglePlayPause(),
                      icon: Icon(player.player.playing
                        ? LucideIcons.pause : LucideIcons.play,
                        color: OrchidStyle.onPill(context), size: 20),
                    ),
              ),
              IconButton.ghost(
                onPressed: player.hasNext ? () => player.playNext() : null,
                icon: const Icon(LucideIcons.skipForward, size: 18),
              ),
              if (!compact) IconButton.ghost(
                onPressed: () => showQueueSheet(context, player),
                icon: const Icon(LucideIcons.listMusic, size: 18),
              ),
              if (!compact) ...[
                const SizedBox(width: 8),
                const Icon(LucideIcons.volume2, size: 17),
                const SizedBox(width: 6),
                SizedBox(
                  width: 104,
                  child: glass.GlassSlider(
                    value: player.volume.clamp(0.0, 1.0).toDouble(),
                    min: 0,
                    max: 1,
                    onChanged: player.setVolume,
                  ),
                ),
              ],
            ],
              ),
            ),
          ),
        );
      },
    );
  }
}


/// A compact floating iOS music pill. Used independently of the desktop
/// miniplayer so iPhone's Liquid Glass dock can animate without relayouting
/// the active Flutter tab tree.
class IOSMiniPlayer extends StatelessWidget {
  final PlayerService player;
  final MusicLibrary? library;
  final bool compact;
  final bool light;

  const IOSMiniPlayer({
    super.key,
    required this.player,
    this.library,
    this.compact = false,
    this.light = false,
  });

  void _openFull(BuildContext context) {
    if (player.current == null) return;
    showFullScreenPlayer(
      context,
      (_) => FullPlayerScreen(player: player, library: library),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final track = player.current;
        if (track == null) return const SizedBox.shrink();
        final label = light ? OrchidStyle.libraryLabel : OrchidStyle.musicText;
        final secondary = light ? OrchidStyle.librarySecondary : OrchidStyle.musicSecondary;
        return PlayerGlass(
          radius: 28,
          settings: light ? OrchidStyle.libraryGlassSettings : OrchidStyle.musicGlassSettings,
          child: Container(
              height: compact ? 56 : 52,
              padding: EdgeInsets.only(left: compact ? 10 : 12, right: 7),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Open Now Playing',
                      child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _openFull(context),
                      child: Row(children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: SizedBox.square(
                            dimension: 38,
                            child: PlayerArtwork(player.addonService.downloads, track),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: label,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                track.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: secondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ]),
                    ),
                    ),
                  ),
                  DownloadStatus.track(player.addonService.downloads,track),
                  if (player.playbackLoading)
                    SizedBox(width: 44, child: Center(child: OrchidLoadingIndicator(color: label)))
                  else Semantics(
                    label: player.player.playing ? 'Pause' : 'Play',
                    child: ios.CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: player.togglePlayPause,
                      child: Icon(
                        player.player.playing
                            ? ios.CupertinoIcons.pause_fill
                            : ios.CupertinoIcons.play_fill,
                        size: 22,
                        color: label,
                      ),
                    ),
                  ),
                  if (!compact)
                    Semantics(
                      label: 'Next track',
                      child: ios.CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: player.hasNext ? () => player.playNext() : null,
                        child: Icon(ios.CupertinoIcons.forward_fill,
                          size: 24, color: player.hasNext ? label : secondary),
                      ),
                    ),
                ],
              ),
            ),
        );
      },
    );
  }
}


/// Thin, borderless progress track with a larger invisible drag target.
class _ThinPlayerSlider extends StatelessWidget {
  final double value;
  final ValueChanged<double>? onChanged;
  final double? width;

  const _ThinPlayerSlider({
    required this.value,
    required this.onChanged,
    this.width,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: 14,
    child: LayoutBuilder(
      builder: (context, bounds) {
        final scheme = Theme.of(context).colorScheme;
        final trackWidth = bounds.maxWidth;
        final progress = value.clamp(0.0, 1.0).toDouble();
        void update(double x) {
          if (onChanged != null && trackWidth > 0) {
            onChanged!((x / trackWidth).clamp(0.0, 1.0).toDouble());
          }
        }
        return MouseRegion(
          cursor: onChanged == null
            ? SystemMouseCursors.basic : SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => update(details.localPosition.dx),
            onHorizontalDragStart: (details) =>
              update(details.localPosition.dx),
            onHorizontalDragUpdate: (details) =>
              update(details.localPosition.dx),
            child: Stack(children: [
              Positioned(
                left: 0, right: 0, top: 8, height: 3,
                child: DecoratedBox(decoration: BoxDecoration(
                  color: scheme.foreground.withValues(alpha: .19),
                  borderRadius: BorderRadius.circular(2),
                )),
              ),
              if (progress > 0)
                Positioned(
                  left: 0, top: 8, height: 3,
                  width: trackWidth * progress,
                  child: DecoratedBox(decoration: BoxDecoration(
                    color: scheme.foreground.withValues(alpha: .85),
                    borderRadius: BorderRadius.circular(2),
                  )),
                ),
            ]),
          ),
        );
      },
    ),
  );
}

/// Persistent desktop player with a centered transport and seek bar.
class DesktopPlayerBar extends StatelessWidget {
  final PlayerService player;
  final MusicLibrary library;
  final List<InstalledAddon> addons;

  /// The panel open beside the page, and what its buttons do. Without these
  /// the buttons open the full player and the queue page.
  final DesktopPanel? panel;
  final ValueChanged<DesktopPanel>? onPanel;

  const DesktopPlayerBar({
    this.panel,
    this.onPanel,
    super.key,
    required this.player,
    required this.library,
    required this.addons,
  });

  void _openFull(BuildContext context) {
    if (player.current == null) return;
    showFullScreenPlayer(
      context,
      (_) => FullPlayerScreen(player: player, library: library),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final track = player.current;
        final active = track != null;
        final scheme = Theme.of(context).colorScheme;
        return LayoutBuilder(builder: (context, constraints) {
          final gap = constraints.maxWidth < 620 ? 4.0 : 12.0;
          return PlayerGlass(
            settings: OrchidStyle.isPaper(context)
                ? OrchidStyle.libraryGlassSettings
                : OrchidStyle.musicGlassSettings,
            quality: glass.GlassQuality.standard,
            radius: 28,
            child: SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(children: [
                  _control(LucideIcons.shuffle,
                      active ? player.toggleShuffle : null, 'Shuffle',
                      active: player.shuffleEnabled,
                      size: 15),
                  _control(ios.CupertinoIcons.backward_fill,
                      active ? player.playPrevious : null, 'Previous track',
                      size: 20),
                  if (player.playbackLoading)
                    const SizedBox(width: 40,
                        child: Center(child: OrchidLoadingIndicator()))
                  else
                    _control(
                        player.player.playing
                            ? ios.CupertinoIcons.pause_fill
                            : ios.CupertinoIcons.play_fill,
                        active ? player.togglePlayPause : null,
                        player.player.playing ? 'Pause' : 'Play',
                        size: 25),
                  _control(ios.CupertinoIcons.forward_fill,
                      active && player.hasNext ? player.playNext : null,
                      'Next track', size: 20),
                  _control(
                      player.repeatMode == OrchidRepeatMode.one
                          ? LucideIcons.repeat1 : LucideIcons.repeat,
                      active ? player.cycleRepeatMode : null, 'Repeat',
                      active: player.repeatMode != OrchidRepeatMode.off,
                      size: 15),
                  SizedBox(width: gap),
                  Expanded(
                    child: active
                        ? _NowPlaying(
                            player: player,
                            library: library,
                            addons: addons,
                            track: track,
                            onOpen: () => _openFull(context))
                        : Center(
                            child: Icon(ios.CupertinoIcons.music_note_2,
                                size: 22, color: scheme.mutedForeground,
                                semanticLabel: 'Nothing playing')),
                  ),
                  SizedBox(width: gap),
                  if (active)
                    SongContextMenu(
                      track: track, player: player, library: library,
                      addonService: player.addonService, addons: addons,
                      openOnTap: true, showMenuButton: false,
                      child: _control(ios.CupertinoIcons.ellipsis, null,
                          'More options', color: scheme.foreground, size: 18),
                    ),
                  _control(ios.CupertinoIcons.quote_bubble,
                      !active ? null : onPanel == null
                          ? () => _openFull(context)
                          : () => onPanel!(DesktopPanel.lyrics), 'Lyrics',
                      active: panel == DesktopPanel.lyrics, size: 18),
                  _control(ios.CupertinoIcons.list_bullet,
                      !active ? null : onPanel == null
                          ? () => showQueueSheet(context, player)
                          : () => onPanel!(DesktopPanel.queue), 'Queue',
                      active: panel == DesktopPanel.queue, size: 18),
                  _control(LucideIcons.airplay,
                      active
                          ? () => showAudioConnectSheet(context, player)
                          : null,
                      'Audio output', size: 17),
                  _VolumeControl(player: player,
                      expanded: constraints.maxWidth >= 780),
                ]),
              ),
            ),
          );
        });
      },
    );
  }
}

String _time(Duration position) {
  final seconds = position.inSeconds < 0 ? 0 : position.inSeconds;
  final minutes = (seconds ~/ 60).toString();
  final remainder = (seconds % 60).toString().padLeft(2, '0');
  if (seconds >= 3600) {
    return '${seconds ~/ 3600}:${(seconds % 3600 ~/ 60).toString().padLeft(2, '0')}:$remainder';
  }
  return '$minutes:$remainder';
}

Widget _control(
  IconData icon,
  VoidCallback? action,
  String label, {
  Color? color,
  bool active = false,
  double size = 17,
}) => Builder(builder: (context) {
  final scheme = Theme.of(context).colorScheme;
  final enabled = action != null;
  final foreground = active ? scheme.primary : color ?? (enabled ? scheme.foreground : scheme.mutedForeground.withValues(alpha: .55));
  return Tooltip(
  tooltip: (_) => TooltipContainer(child: Text(label)),
  child: Semantics(button: true, enabled: enabled, label: label,
  child: MouseRegion(
  cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
  child: GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: action,
    child: Container(
      width: 32, height: 32,
      decoration: BoxDecoration(shape: BoxShape.circle,
        color: scheme.primary.withValues(alpha: active ? .13 : 0)),
      child: Center(child: Icon(icon, size: size, color: foreground)),
    ),
  ),
)));
});

/// Artwork, track text, times and a hairline seek bar.
class _NowPlaying extends StatefulWidget {
  const _NowPlaying({
    required this.player,
    required this.library,
    required this.addons,
    required this.track,
    required this.onOpen,
  });

  final PlayerService player;
  final MusicLibrary library;
  final List<InstalledAddon> addons;
  final TrackResult track;
  final VoidCallback onOpen;

  @override
  State<_NowPlaying> createState() => _NowPlayingState();
}

class _NowPlayingState extends State<_NowPlaying> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final _NowPlaying(:player, :library, :addons, :track, :onOpen) = widget;
    final scheme = Theme.of(context).colorScheme;
    final quality = player.resolving ? null : player.qualityLabel;
    final source = player.resolving ? null : PlaybackSource.nameOf(player);
    return StreamBuilder<Duration>(
        stream: player.player.progressStream,
        initialData: player.player.position,
        builder: (context, snapshot) {
          final duration = player.player.duration ??
              Duration(seconds: track.duration ?? 0);
          final total = duration.inMilliseconds;
          final elapsed = total > 0
              ? snapshot.data!.inMilliseconds.clamp(0, total) : 0;
          return MouseRegion(
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: Stack(children: [
            Positioned.fill(
              bottom: 4,
              child: Row(children: [
                Semantics(
                  button: true,
                  label: 'Open Now Playing',
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onOpen,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: SizedBox.square(dimension: 38,
                          child: PlayerArtwork(
                              player.addonService.downloads, track)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onOpen,
                        child: Text(track.title,
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: scheme.foreground,
                                fontSize: 14, fontWeight: FontWeight.w500)),
                      ),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => openArtistPage(context,
                              artist: track.artist, player: player,
                              addonService: player.addonService,
                              addons: addons, library: library),
                          child: Text.rich(
                              TextSpan(text: [track.artist,
                                if (track.album?.isNotEmpty == true) track.album!,
                              ].join(' — '), children: [
                                if (source != null)
                                  WidgetSpan(
                                      alignment: PlaceholderAlignment.middle,
                                      child: Padding(
                                        padding: const EdgeInsets.only(left: 7),
                                        child: SourceIcon(source, size: 12),
                                      )),
                                if (quality?.isNotEmpty == true)
                                  TextSpan(text: '  ·  $quality',
                                      style: const TextStyle(fontSize: 11)),
                              ]),
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: scheme.mutedForeground,
                                  fontSize: 13)),
                        ),
                      ),
                    ],
                  ),
                ),
                if (total > 0 && _hovered)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text(
                        '${_time(Duration(milliseconds: elapsed))} / ${_time(duration)}',
                        style: TextStyle(
                            color: scheme.mutedForeground, fontSize: 11)),
                  ),
                DownloadStatus.track(player.addonService.downloads, track),
                ListenableBuilder(
                  listenable: library,
                  builder: (context, _) {
                    final saved = SavedSong(track.title, track.artist,
                        album: track.album, artwork: track.artworkUrl,
                        duration: track.duration);
                    final liked = library.isFavorite(saved);
                    return _control(
                        liked ? ios.CupertinoIcons.star_fill
                            : ios.CupertinoIcons.star,
                        () => library.toggleFavorite(saved),
                        liked ? 'Remove favorite' : 'Favorite',
                        color: liked ? OrchidStyle.star : scheme.mutedForeground,
                        size: 15);
                  },
                ),
              ]),
            ),
            Positioned(
              left: 0, right: 0, bottom: 0,
              child: _ThinPlayerSlider(
                value: total > 0 ? elapsed / total : 0,
                onChanged: total > 0
                    ? (value) => player.seek(
                        Duration(milliseconds: (value * total).round()))
                    : null,
              ),
            ),
          ]));
        },
    );
  }
}

/// Volume slider, folded behind its speaker button when space is short.
class _VolumeControl extends StatefulWidget {
  const _VolumeControl({required this.player, required this.expanded});
  final PlayerService player;
  final bool expanded;

  @override
  State<_VolumeControl> createState() => _VolumeControlState();
}

class _VolumeControlState extends State<_VolumeControl> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final volume = widget.player.volume;
    return MouseRegion(
      onEnter: (_) => setState(() => _open = true),
      onExit: (_) => setState(() => _open = false),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero : const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.centerRight,
          child: _open || widget.expanded
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: _ThinPlayerSlider(width: 76, value: volume,
                      onChanged: widget.player.setVolume))
              : const SizedBox(height: 14),
        ),
        _control(
            volume <= 0
                ? ios.CupertinoIcons.speaker_slash_fill
                : volume < .5
                    ? ios.CupertinoIcons.speaker_1_fill
                    : ios.CupertinoIcons.speaker_3_fill,
            () => setState(() => _open = true), 'Volume',
            size: 17),
      ]),
    );
  }
}
