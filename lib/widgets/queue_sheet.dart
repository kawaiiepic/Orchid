import 'liquid_artwork_background.dart';
import '../services/downloads.dart';
import 'download_status.dart';
import 'package:flutter/widgets.dart' as fw;
import 'package:shadcn_flutter/shadcn_flutter.dart';
import '../services/music_library.dart';
import 'song_context_menu.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;

import '../models/addon.dart';
import '../services/player_service.dart';
import '../services/playback_failure.dart';
import 'track_duration.dart';
import 'player_artwork_fallback.dart';
import 'orchid_style.dart';
import 'mobile_section_navigation.dart';

/// Queue and listening history open as a real page instead of an overlay.
void showQueueSheet(BuildContext context, PlayerService player) {
  // The fullscreen player is on the root navigator. Pushing onto the
  // shell's nested content navigator would place Queue *behind* the player.
  final navigator = Navigator.of(context, rootNavigator: true);
  if (OrchidStyle.iosDockClearance(context)>0) {
    pushMobileSection(navigator.overlay!.context, (_) => MobileSectionNavigation(
      title:'Queue',child:SafeArea(top:false,child:_QueueDrawerBody(player:player))));
    return;
  }
  navigator.push(ShadcnPageRoute<void>(
    builder: (_) => OrchidArtworkTheme(child: Scaffold(
      child: ListenableBuilder(
        listenable: player,
        child: SafeArea(child: Center(child: Padding(
          padding: const EdgeInsets.all(18),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: _QueueDrawerBody(player: player),
          ),
        ))),
        builder: (context, child) => LiquidArtworkBackground(
          artwork: player.current == null ? null :
              PlayerArtwork(player.addonService.downloads, player.current!),
          child: child!,
        ),
      ),
    )),
  ));
}

class _QueueDrawerBody extends StatelessWidget {
  final PlayerService player;

  const _QueueDrawerBody({required this.player});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final count = player.queue.length - player.queueIndex - 1;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(children: [
                if (OrchidStyle.iosDockClearance(context) == 0)
                  const Text('Queue', style: TextStyle(fontSize: 26,
                      letterSpacing: -.7, fontWeight: FontWeight.w700)),
                const Spacer(),
                Text('$count up next', style: const TextStyle(fontSize: 13)).muted(),
                const SizedBox(width: 8),
                if (OrchidStyle.iosDockClearance(context) == 0)
                  IconButton(
                    variance: ButtonVariance.ghost,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(LucideIcons.x, size: 18),
                  ),
              ]),
            ),
            Expanded(child: QueuePanelBody(player: player, closeOnPlay: true)),
          ],
        );
      },
    );
  }
}

/// AutoPlay switch, upcoming songs and history, shared by the queue page and
/// the panel beside desktop pages.
class QueuePanelBody extends StatelessWidget {
  const QueuePanelBody({super.key, required this.player, this.library,
    this.addons = const [], this.closeOnPlay = false});
  final PlayerService player;
  final MusicLibrary? library;
  final List<InstalledAddon> addons;
  final bool closeOnPlay;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 8),
        Row(children: [
          _pill(context, LucideIcons.infinity, 'AutoPlay', player.keepPlaying,
            'Find more music when the queue ends',
            () => player.setKeepPlaying(!player.keepPlaying)),
          const SizedBox(width: 8),
          _pill(context, LucideIcons.shuffle, 'Shuffle', player.shuffleEnabled,
            'Shuffle the queue', player.toggleShuffle),
        ]),
        const SizedBox(height: 8),
        Expanded(child: _QueueList(player: player, mobile: false,
          library: library, addons: addons, closeOnPlay: closeOnPlay)),
      ]),
    ),
  );

  Widget _pill(BuildContext context, IconData icon, String label, bool on,
      String hint, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    final color = on ? OrchidStyle.onPill(context) : scheme.foreground;
    return Expanded(child: Semantics(
      button: true, toggled: on, label: label, hint: hint,
      excludeSemantics: true, onTap: onTap,
      child: MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 34,
          decoration: BoxDecoration(
            color: on ? OrchidStyle.pill(context).withValues(alpha: .84)
                : scheme.foreground.withValues(alpha: .09),
            borderRadius: BorderRadius.circular(17)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 13.5,
              fontWeight: FontWeight.w500, color: color)),
          ]),
        ),
      )),
    ));
  }
}

/// Inline queue for Now Playing. The player owns the header and transport.
class MobilePlaybackQueue extends StatefulWidget {
  const MobilePlaybackQueue({super.key, required this.player});
  final PlayerService player;

  @override
  State<MobilePlaybackQueue> createState() => _MobilePlaybackQueueState();
}

class _MobilePlaybackQueueState extends State<MobilePlaybackQueue> {
  bool history = false;

  Widget _option(String label, IconData icon, bool active, VoidCallback onTap) =>
    Expanded(child: Semantics(
      label: label, button: true, toggled: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 38,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: active ? const Color(0xB3FFFFFF) : const Color(0x26FFFFFF),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(icon, size: 18,
            color: active ? OrchidStyle.ink : OrchidStyle.musicText),
        ),
      ),
    ));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.player,
    builder: (context, _) => _content(context),
  );

  Widget _content(BuildContext context) {
    final player = widget.player;
    final repeat = player.repeatMode;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        _option('Shuffle', LucideIcons.shuffle, player.shuffleEnabled, player.toggleShuffle),
        _option('Repeat: ${repeat.name}',
          repeat == OrchidRepeatMode.one ? LucideIcons.repeat1 : LucideIcons.repeat,
          repeat != OrchidRepeatMode.off, player.cycleRepeatMode),
        _option('Keep Playing', LucideIcons.infinity, player.keepPlaying,
          () => player.setKeepPlaying(!player.keepPlaying)),
        _option('History', LucideIcons.history, history,
          () => setState(() => history = !history)),
      ]),
      const SizedBox(height: 9),
      Expanded(child: _QueueList(player: player, mobile: true, history: history)),
    ]);
  }
}

class _QueueList extends StatelessWidget {
  const _QueueList({required this.player, required this.mobile, this.history = false,
    this.library, this.addons = const [], this.closeOnPlay = false});
  final MusicLibrary? library;
  final List<InstalledAddon> addons;
  final bool closeOnPlay;
  final PlayerService player;
  final bool mobile;
  final bool history;

  Future<void> _play(BuildContext context, TrackResult track, [int? index]) async {
    if (closeOnPlay) Navigator.of(context).maybePop();
    try {
      if (index != null) {
        await player.playQueueIndex(index);
      } else {
        await player.playTrack(track);
      }
    } on PlaybackFailure {
      // The player already shows the error and retry action.
    }
  }

  @override
  Widget build(BuildContext context) {
    final start = (player.queueIndex + 1).clamp(0, player.queue.length);
    final upcoming = player.queue.length - start;
    final suggestions = player.keepPlaying ? player.recommendations : <TrackResult>[];
    final recent = player.history.reversed.toList();
    final color = mobile ? OrchidStyle.musicText : Theme.of(context).colorScheme.foreground;
    Widget heading(String label, {VoidCallback? clear, String? subtitle,
        IconData? icon}) => fw.SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Row(children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: color), const SizedBox(width: 5)],
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(color: color,
                fontWeight: FontWeight.w700, fontSize: 17, letterSpacing: -.3)),
              if (subtitle != null) Text(subtitle, style: TextStyle(
                fontSize: 13, color: color.withValues(alpha: .6))),
            ])),
          if (clear != null) _ClearButton(onClear: clear,
            color: mobile ? color.withValues(alpha: .72) : OrchidStyle.destructive(context)),
        ]),
      ),
    );
    Widget tile(TrackResult track, VoidCallback onTap) {
      final row = _TrackTile(downloads: player.addonService.downloads,
        track: track, subtitle: '', album: !mobile, onTap: onTap);
      return library == null ? row : SongContextMenu(track: track,
        player: player, library: library!, addons: addons,
        addonService: player.addonService, showMenuButton: false, child: row);
    }
    return fw.CustomScrollView(
      key: ValueKey(history),
      slivers: [
        if (!history) ...[
          if (closeOnPlay && player.current != null)
            fw.SliverToBoxAdapter(child: _TrackTile(
              downloads: player.addonService.downloads,
              track: player.current!, subtitle: 'Now playing', highlighted: true,
              onTap: () => Navigator.of(context).maybePop(),
            )),
          if (upcoming > 0 || suggestions.isEmpty)
            heading('Queue', clear: upcoming > 0 ? player.clearUpcoming : null),
          if (upcoming == 0 && suggestions.isEmpty)
            fw.SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(child: Text(player.recommendationsLoading ?
                'Finding music…' : 'Queue is empty').muted()),
            )),
          fw.SliverReorderableList(
            itemCount: upcoming,
            onReorderItem: (from, to) => player.moveUpcoming(start + from, start + to),
            itemBuilder: (context, i) {
              final index = start + i;
              final track = player.queue[index];
              return Row(
                key: ValueKey((index, track)),
                children: [
                  Expanded(child: tile(track, () => _play(context, track, index))),
                  SizedBox.square(dimension: mobile ? 44 : 32, child: Semantics(label: 'Remove ${track.title} from queue', button: true,
                    child: IconButton(
                      variance: ButtonVariance.ghost,
                      icon: Icon(LucideIcons.circleMinus, color: color.withValues(alpha: .5), size: 17),
                      onPressed: () => player.removeUpcoming(index),
                    ))),
                  if (upcoming > 1)
                    fw.ReorderableDragStartListener(
                      index: i,
                      child: Semantics(label: 'Reorder ${track.title}',
                        onIncrease: i > 0 ? () => player.moveUpcoming(index, index - 1) : null,
                        onDecrease: i + 1 < upcoming ? () => player.moveUpcoming(index, index + 1) : null,
                        child: SizedBox(width: mobile ? 44 : 28, height: 44,
                          child: Icon(CupertinoIcons.line_horizontal_3, color: color.withValues(alpha: .5), size: 20))),
                    ),
                ],
              );
            },
          ),
          if (suggestions.isNotEmpty) heading('AutoPlay',
            icon: LucideIcons.infinity, subtitle: 'Similar music will keep playing'),
          fw.SliverList.builder(itemCount: suggestions.length, itemBuilder: (context, i) =>
            tile(suggestions[i], () => _play(context, suggestions[i]))),
        ],
        if (history || (!mobile && recent.isNotEmpty)) ...[
          heading(mobile ? 'Recently Played' : 'History',
            clear: recent.isEmpty ? null : player.clearHistory),
          if (recent.isEmpty)
            const fw.SliverToBoxAdapter(child: Center(child: Text('No listening history'))),
          fw.SliverList.builder(itemCount: recent.length, itemBuilder: (context, i) =>
            tile(recent[i], () => _play(context, recent[i]))),
        ],
      ],
    );
  }
}

/// Asks once more before clearing a list.
class _ClearButton extends StatefulWidget {
  const _ClearButton({required this.onClear, required this.color});
  final VoidCallback onClear;
  final Color color;

  @override
  State<_ClearButton> createState() => _ClearButtonState();
}

class _ClearButtonState extends State<_ClearButton> {
  bool confirming = false;

  @override
  Widget build(BuildContext context) => Row(children: [
    if (confirming)
      GhostButton(onPressed: () => setState(() => confirming = false),
          child: Text('Cancel', style: TextStyle(color: widget.color, fontSize: 13))),
    GhostButton(
      onPressed: () {
        if (confirming) {
          widget.onClear();
          setState(() => confirming = false);
        } else {
          setState(() => confirming = true);
        }
      },
      child: Text(confirming ? 'Clear all' : 'Clear', style: TextStyle(color: widget.color, fontSize: 13)),
    ),
  ]);
}

class _TrackTile extends StatelessWidget {
  final Downloads downloads;
  final TrackResult track;
  final String subtitle;
  final bool highlighted;
  final bool album;
  final VoidCallback onTap;

  const _TrackTile({
    required this.downloads,
    required this.track,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
    this.album = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final side = highlighted ? 54.0 : 44.0;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: highlighted ? 12 : 6),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(highlighted ? 9 : 6),
              child: SizedBox.square(dimension: side, child: PlayerArtwork(downloads, track)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: highlighted ? 18 : 15,
                      fontWeight: FontWeight.w500, letterSpacing: -.2,
                      color: scheme.foreground),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [track.artist, if (subtitle.isNotEmpty) subtitle
                      else if (album && track.album?.isNotEmpty == true) track.album!].join(' — '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: scheme.mutedForeground),
                  ),
                ],
              ),
            ),
            DownloadStatus.track(downloads, track),
            if(!album && trackDurationLabel(track.duration)!=null && MediaQuery.sizeOf(context).width >= 370) ...[
              const SizedBox(width: 6),
              Text(trackDurationLabel(track.duration)!, style: TextStyle(
                fontSize: 12, color: scheme.mutedForeground)),
              const SizedBox(width:8),
            ],
            if (highlighted)
              Icon(LucideIcons.audioLines, size: 16, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}
