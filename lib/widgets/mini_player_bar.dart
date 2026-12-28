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
                  color: Theme.of(context).colorScheme.primary,
                  shape: BoxShape.circle,
                ),
                child: player.playbackLoading
                  ? const Center(child: OrchidLoadingIndicator(color: OrchidStyle.ink))
                  : nativeIOS
                  ? ios.CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: () => player.togglePlayPause(),
                      child: Icon(player.player.playing
                        ? ios.CupertinoIcons.pause_fill : ios.CupertinoIcons.play_fill,
                        color: Theme.of(context).colorScheme.primaryForeground, size: 21),
                    )
                  : IconButton.ghost(
                      onPressed: () => player.togglePlayPause(),
                      icon: Icon(player.player.playing
                        ? LucideIcons.pause : LucideIcons.play,
                        color: Theme.of(context).colorScheme.primaryForeground, size: 20),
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
                left: 0, right: 0, top: 5, height: 4,
                child: DecoratedBox(decoration: BoxDecoration(
                  color: scheme.foreground.withValues(alpha: .19),
                  borderRadius: BorderRadius.circular(2),
                )),
              ),
              if (progress > 0)
                Positioned(
                  left: 0, top: 5, height: 4,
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

  const DesktopPlayerBar({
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
    double size = 17,
  }) => Builder(builder: (context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = action != null;
    final foreground = enabled ? color ?? scheme.foreground : scheme.mutedForeground.withValues(alpha: .55);
    return Tooltip(
    tooltip: (_) => TooltipContainer(child: Text(label)),
    child: Semantics(button: true, enabled: enabled, label: label,
    child: MouseRegion(
    cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: action,
      child: SizedBox(
        width: 36, height: 36,
        child: Center(child: Icon(icon, size: size, color: foreground)),
      ),
    ),
  )));
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final track = player.current;
        final active = track != null;
        final scheme = Theme.of(context).colorScheme;
        final accent = scheme.primary;
        return LayoutBuilder(builder: (context, constraints) {
          final narrow = constraints.maxWidth < 800;
          return PlayerGlass(
            settings: OrchidStyle.isPaper(context)
                ? OrchidStyle.libraryGlassSettings
                : OrchidStyle.musicGlassSettings,
            quality: glass.GlassQuality.standard,
            radius: 32,
            child: SizedBox(
              height: 64,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(children: [
                  _control(LucideIcons.shuffle,
                      active ? player.toggleShuffle : null, 'Shuffle',
                      color: player.shuffleEnabled
                          ? accent : scheme.mutedForeground,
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
                        size: 27),
                  _control(ios.CupertinoIcons.forward_fill,
                      active && player.hasNext ? player.playNext : null,
                      'Next track', size: 20),
                  _control(
                      player.repeatMode == OrchidRepeatMode.one
                          ? LucideIcons.repeat1 : LucideIcons.repeat,
                      active ? player.cycleRepeatMode : null, 'Repeat',
                      color: player.repeatMode != OrchidRepeatMode.off
                          ? accent : scheme.mutedForeground,
                      size: 15),
                  SizedBox(width: narrow ? 6 : 16),
                  Expanded(
                    child: active
                        ? _nowPlaying(context, track, scheme)
                        : Center(
                            child: Icon(ios.CupertinoIcons.music_note_2,
                                size: 22, color: scheme.mutedForeground,
                                semanticLabel: 'Nothing playing')),
                  ),
                  SizedBox(width: narrow ? 6 : 16),
                  _control(LucideIcons.messageSquareQuote,
                      active ? () => _openFull(context) : null, 'Lyrics',
                      size: 17),
                  _control(LucideIcons.listMusic,
                      active ? () => showQueueSheet(context, player) : null,
                      'Queue', size: 17),
                  _control(LucideIcons.airplay,
                      active
                          ? () => showAudioConnectSheet(context, player)
                          : null,
                      'Audio output', size: 17),
                  const SizedBox(width: 4),
                  Icon(ios.CupertinoIcons.speaker_2_fill,
                      color: scheme.mutedForeground, size: 15),
                  const SizedBox(width: 7),
                  _ThinPlayerSlider(
                    width: narrow ? 48 : 78,
                    value: player.volume,
                    onChanged: player.setVolume,
                  ),
                  const SizedBox(width: 6),
                ]),
              ),
            ),
          );
        });
      },
    );
  }

  /// Artwork, track text and the seek line share one block, as in a compact
  /// now-playing display.
  Widget _nowPlaying(BuildContext context, TrackResult track,
      ColorScheme scheme) {
    final small = TextStyle(color: scheme.mutedForeground, fontSize: 11);
    return Row(children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openFull(context),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Semantics(
            button: true,
            label: 'Open Now Playing',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: SizedBox.square(dimension: 44,
                child: PlayerArtwork(player.addonService.downloads, track)),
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
            Row(children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openFull(context),
                  child: Text(track.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: scheme.foreground,
                          fontSize: 13.5, fontWeight: FontWeight.w600)),
                ),
              ),
              DownloadStatus.track(player.addonService.downloads, track),
            ]),
            Row(children: [
              Flexible(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => openArtistPage(context,
                        artist: track.artist, player: player,
                        addonService: player.addonService,
                        addons: addons, library: library),
                    child: Text(track.artist,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: scheme.mutedForeground, fontSize: 12)),
                  ),
                ),
              ),
              if (!player.resolving && player.qualityLabel?.isNotEmpty == true)
                Flexible(
                  child: Text('  ·  ${player.qualityLabel!}',
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: small),
                ),
            ]),
            StreamBuilder<Duration>(
              stream: player.player.positionStream,
              builder: (context, snapshot) {
                final duration = player.player.duration ??
                    Duration(seconds: track.duration ?? 0);
                final total = duration.inMilliseconds;
                final elapsed = total > 0
                    ? (snapshot.data ?? Duration.zero).inMilliseconds
                        .clamp(0, total)
                    : 0;
                return Row(children: [
                  SizedBox(width: 32, child: Text(
                      _time(Duration(milliseconds: elapsed)), style: small)),
                  Expanded(
                    child: _ThinPlayerSlider(
                      value: total > 0 ? elapsed / total : 0,
                      onChanged: total > 0
                          ? (value) => player.seek(Duration(
                              milliseconds: (value * total).round()))
                          : null,
                    ),
                  ),
                  SizedBox(width: 38, child: Text(
                      total > 0
                          ? '-${_time(Duration(milliseconds: total - elapsed))}'
                          : '–:––',
                      textAlign: TextAlign.right, style: small)),
                ]);
              },
            ),
          ],
        ),
      ),
      ListenableBuilder(
        listenable: library,
        builder: (context, _) {
          final saved = SavedSong(track.title, track.artist,
              album: track.album, artwork: track.artworkUrl,
              duration: track.duration);
          final liked = library.isFavorite(saved);
          return _control(
              liked ? ios.CupertinoIcons.star_fill : ios.CupertinoIcons.star,
              () => library.toggleFavorite(saved),
              liked ? 'Remove favorite' : 'Favorite',
              color: liked ? scheme.primary : scheme.mutedForeground,
              size: 16);
        },
      ),
    ]);
  }
}
