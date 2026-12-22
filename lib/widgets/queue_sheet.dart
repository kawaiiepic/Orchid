import 'liquid_artwork_background.dart';
import 'player_glass.dart';
import '../services/downloads.dart';
import 'download_status.dart';
import 'package:flutter/widgets.dart' as fw;
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'orchid_adaptive_controls.dart';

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

        return PlayerGlass(
          settings: OrchidStyle.isPaper(context)
              ? OrchidStyle.libraryGlassSettings : OrchidStyle.musicGlassSettings,
          radius: 28,
          child: SizedBox(
            width: double.infinity,
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (OrchidStyle.iosDockClearance(context)>0)
                Padding(padding:const EdgeInsets.all(14),child:Text('$count up next').small().muted())
              else Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                child: Row(
                  children: [
                    const Text('Queue', style: TextStyle(fontSize: 26, letterSpacing: -.7, fontWeight: FontWeight.w700)),
                    const Spacer(),
                    Text('$count up next', style: const TextStyle(fontSize: 13)).muted(),
                    const SizedBox(width: 8),
                    IconButton(
                      variance: ButtonVariance.ghost,
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(LucideIcons.x, size: 18),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Row(
                  children: [
                    const Icon(LucideIcons.audioLines, size: 18),
                    const SizedBox(width: 10),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Keep Playing').semiBold(),
                        const Text('Find more music when the queue ends')
                            .xSmall().muted(),
                      ],
                    )),
                    OrchidAdaptiveControls.button(
                      onPressed: () => player.setKeepPlaying(!player.keepPlaying),
                      child: Text(player.keepPlaying ? 'On' : 'Off'),
                    ),
                  ],
                ),
              ),
              const Divider(),
              Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _QueueList(player: player, mobile: false))),
            ],
            ),
          ),
        );
      },
    );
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
          height: 36,
          margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
          decoration: BoxDecoration(
            color: active ? const Color(0xE6FFFFFF) : const Color(0x00FFFFFF),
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
      PlayerGlass(radius: 22, child: Row(children: [
        _option('Shuffle', LucideIcons.shuffle, player.shuffleEnabled, player.toggleShuffle),
        _option('Repeat: ${repeat.name}',
          repeat == OrchidRepeatMode.one ? LucideIcons.repeat1 : LucideIcons.repeat,
          repeat != OrchidRepeatMode.off, player.cycleRepeatMode),
        _option('Keep Playing', LucideIcons.infinity, player.keepPlaying,
          () => player.setKeepPlaying(!player.keepPlaying)),
        _option('History', LucideIcons.history, history,
          () => setState(() => history = !history)),
      ])),
      const SizedBox(height: 9),
      Expanded(child: _QueueList(player: player, mobile: true, history: history)),
    ]);
  }
}

class _QueueList extends StatelessWidget {
  const _QueueList({required this.player, required this.mobile, this.history = false});
  final PlayerService player;
  final bool mobile;
  final bool history;

  Future<void> _play(BuildContext context, TrackResult track, [int? index]) async {
    if (!mobile) Navigator.of(context).maybePop();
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
    Widget heading(String label, {bool clear = false}) => fw.SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: color,
            fontWeight: FontWeight.w700, fontSize: 20, letterSpacing: -.5))),
          if (clear) _ClearUpcoming(player: player, color: color),
        ]),
      ),
    );
    return fw.CustomScrollView(
      key: ValueKey(history),
      slivers: [
        if (!history) ...[
          if (!mobile && player.current != null)
            fw.SliverToBoxAdapter(child: _TrackTile(
              downloads: player.addonService.downloads,
              track: player.current!, subtitle: 'Now playing', highlighted: true,
              onTap: () => Navigator.of(context).maybePop(),
            )),
          heading(upcoming == 0 && suggestions.isNotEmpty ? 'Continue Playing' : 'Up Next',
              clear: upcoming > 0),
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
                  Expanded(child: _TrackTile(downloads: player.addonService.downloads, track: track, subtitle: '',
                    onTap: () => _play(context, track, index))),
                  SizedBox.square(dimension: 44, child: Semantics(label: 'Remove ${track.title} from queue', button: true,
                    child: IconButton(
                      variance: ButtonVariance.ghost,
                      icon: Icon(LucideIcons.circleMinus, color: color, size: 18),
                      onPressed: () => player.removeUpcoming(index),
                    ))),
                  if (upcoming > 1)
                    fw.ReorderableDragStartListener(
                      index: i,
                      child: Semantics(label: 'Reorder ${track.title}',
                        onIncrease: i > 0 ? () => player.moveUpcoming(index, index - 1) : null,
                        onDecrease: i + 1 < upcoming ? () => player.moveUpcoming(index, index + 1) : null,
                        child: SizedBox(width: 44, height: 44,
                          child: Icon(LucideIcons.gripVertical, color: color, size: 18))),
                    ),
                ],
              );
            },
          ),
          if (suggestions.isNotEmpty && upcoming > 0) heading('Similar music'),
          fw.SliverList.builder(itemCount: suggestions.length, itemBuilder: (context, i) =>
            _TrackTile(downloads: player.addonService.downloads, track: suggestions[i], subtitle: '',
              onTap: () => _play(context, suggestions[i]))),
        ],
        if (history || (!mobile && recent.isNotEmpty)) ...[
          heading('Recently Played'),
          if (recent.isEmpty)
            const fw.SliverToBoxAdapter(child: Center(child: Text('No listening history'))),
          fw.SliverList.builder(itemCount: recent.length, itemBuilder: (context, i) =>
            _TrackTile(downloads: player.addonService.downloads, track: recent[i], subtitle: '', onTap: () => _play(context, recent[i]))),
        ],
      ],
    );
  }
}

class _ClearUpcoming extends StatefulWidget {
  const _ClearUpcoming({required this.player, required this.color});
  final PlayerService player;
  final Color color;

  @override
  State<_ClearUpcoming> createState() => _ClearUpcomingState();
}

class _ClearUpcomingState extends State<_ClearUpcoming> {
  bool confirming = false;

  @override
  Widget build(BuildContext context) => Row(children: [
    if (confirming)
      GhostButton(onPressed: () => setState(() => confirming = false),
          child: Text('Cancel', style: TextStyle(color: widget.color, fontSize: 13))),
    GhostButton(
      onPressed: () {
        if (confirming) {
          widget.player.clearUpcoming();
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
  final VoidCallback onTap;

  const _TrackTile({
    required this.downloads,
    required this.track,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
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
                      fontWeight: FontWeight.w600, letterSpacing: -.2,
                      color: highlighted ? (OrchidStyle.isPaper(context)
                        ? OrchidStyle.libraryAccent : OrchidStyle.musicAccent) : scheme.foreground),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle.isEmpty ? track.artist : '${track.artist} · $subtitle',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: scheme.mutedForeground),
                  ),
                ],
              ),
            ),
            DownloadStatus.track(downloads, track),
            if(trackDurationLabel(track.duration)!=null && MediaQuery.sizeOf(context).width >= 370) ...[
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
