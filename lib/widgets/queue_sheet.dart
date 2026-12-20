import 'package:cached_network_image/cached_network_image.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'orchid_adaptive_controls.dart';

import '../models/addon.dart';
import '../services/player_service.dart';
import 'track_duration.dart';
import 'orchid_style.dart';

/// Queue and listening history open as a real page instead of an overlay.
void showQueueSheet(BuildContext context, PlayerService player) {
  // The fullscreen player is on the root navigator. Pushing onto the
  // shell's nested content navigator would place Queue *behind* the player.
  Navigator.of(context, rootNavigator: true)
      .push(ShadcnPageRoute<void>(
    builder: (_) => Scaffold(
      child: SafeArea(child: _QueueDrawerBody(player: player)),
    ),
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
        final queue = player.queue;
        final history = player.history;
        final suggestions = player.recommendations;
        final idx = player.queueIndex;

        return OrchidGlassPanel(
          radius: 18,
          child: SizedBox(
            width: double.infinity,
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                child: Row(
                  children: [
                    const Text('Queue').large().semiBold(),
                    const Spacer(),
                    Text('${queue.length} tracks').xSmall().muted(),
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
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
                  children: [
                    if (history.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                        child: const Text('Recently played').small().muted(),
                      ),
                      ...history.reversed.map(
                        (t) => _TrackTile(
                          track: t,
                          subtitle: 'History',
                          onTap: () {
                            player.playTrack(t);
                            Navigator.of(context).maybePop();
                          },
                        ),
                      ),
                      const Divider(),
                    ],
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                      child: const Text('Up next').small().muted(),
                    ),
                    if (queue.isEmpty)
                       Padding(
                        padding: const EdgeInsets.all(16),
                        child: const Text('Queue is empty').muted(),
                      )
                    else
                      ...List.generate(queue.length, (i) {
                        final t = queue[i];
                        final isCurrent = i == idx;
                        return _TrackTile(
                          track: t,
                          subtitle: isCurrent
                              ? 'Now playing'
                              : (i < idx ? 'Played' : 'Up next'),
                          highlighted: isCurrent,
                          onTap: () {
                            player.playTrack(t, fromQueue: queue);
                            Navigator.of(context).maybePop();
                          },
                        );
                      }),
                    if (player.keepPlaying) ...[
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 9, 8, 7),
                        child: Row(children: [
                          const Icon(LucideIcons.sparkles, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: const Text('Playing Next · Keep Playing').semiBold(),
                          ),
                          if (player.recommendationsLoading)
                            const Text('Finding…').xSmall().muted(),
                        ]),
                      ),
                      if (suggestions.isEmpty && !player.recommendationsLoading)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: const Text('No suggestions yet.').small().muted(),
                        ),
                      ...suggestions.map((t) => _TrackTile(
                        track: t,
                        subtitle: 'Recommended',
                        onTap: () {
                          player.playTrack(t);
                          Navigator.of(context).maybePop();
                        },
                      )),
                    ],
                  ],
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
        child: Container(
          height: 36,
          margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
          decoration: BoxDecoration(
            color: active ? const Color(0xDFFFFFFF) : const Color(0x1FFFFFFF),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(icon, size: 18,
            color: active ? OrchidStyle.ink : OrchidStyle.musicText),
        ),
      ),
    ));

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final start = (player.queueIndex + 1).clamp(0, player.queue.length);
    final upcoming = player.queue.length - start;
    final suggestions = player.keepPlaying ? player.recommendations.length : 0;
    final count = history ? player.history.length : upcoming + suggestions;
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
      Text(history ? 'Recently Played' : upcoming > 0 || !player.keepPlaying
          ? 'Up Next' : 'Continue Playing',
        style: const TextStyle(color: OrchidStyle.musicText,
          fontWeight: FontWeight.w700, fontSize: 17)),
      Expanded(child: count == 0
        ? Center(child: Text(history ? 'No listening history' :
            player.recommendationsLoading ? 'Finding music…' : 'Queue is empty',
            style: const TextStyle(color: OrchidStyle.musicSecondary)))
        : ListView.builder(
            key: ValueKey(history),
            padding: const EdgeInsets.only(top: 6, bottom: 12),
            itemCount: count,
            itemBuilder: (context, index) {
              final queued = !history && index < upcoming;
              final track = history ? player.history[player.history.length - 1 - index]
                : queued ? player.queue[start + index] : player.recommendations[index - upcoming];
              final tile = _TrackTile(
                track: track, subtitle: '',
                onTap: () => player.playTrack(track, fromQueue: queued ? player.queue : null),
              );
              if (history || index != upcoming) return tile;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Similar music', style: TextStyle(color: OrchidStyle.musicSecondary)),
                tile,
              ]);
            },
          )),
    ]);
  }
}

class _TrackTile extends StatelessWidget {
  final TrackResult track;
  final String subtitle;
  final bool highlighted;
  final VoidCallback onTap;

  const _TrackTile({
    required this.track,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: subtitle.isEmpty ? const EdgeInsets.symmetric(vertical: 4)
            : const EdgeInsets.all(8),
        child: Row(
          children: [
            if (track.artworkUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: CachedNetworkImage(
                  imageUrl: track.artworkUrl!,
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                ),
              )
            else
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.muted,
                  borderRadius: BorderRadius.circular(6),
                ),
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
                  ).semiBold(),
                  Text(
                    subtitle.isEmpty ? track.artist : '${track.artist} · $subtitle',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ).xSmall().muted(),
                ],
              ),
            ),
            if(trackDurationLabel(track.duration)!=null) ...[
              Text(trackDurationLabel(track.duration)!).xSmall().muted(),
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
