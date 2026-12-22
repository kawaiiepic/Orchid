import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../models/addon.dart';
import '../services/downloads.dart';
import '../services/music_library.dart';
import 'orchid_style.dart';

/// Place between a flexible track label and its trailing actions.
class DownloadStatus extends StatelessWidget {
  final Downloads store;
  final SavedSong song;
  const DownloadStatus(this.store, this.song, {super.key});
  DownloadStatus.track(this.store, TrackResult track, {super.key})
      : song = Downloads.songOf(track);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final saved = store.contains(song);
          if (!saved && !store.busy(song)) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: saved
                ? Icon(LucideIcons.circleArrowDown,
                    size: 16,
                    color: OrchidStyle.isPaper(context)
                        ? OrchidStyle.libraryAccent
                        : OrchidStyle.violet,
                    semanticLabel: 'Downloaded')
                : Semantics(
                    label: 'Downloading',
                    child: const SizedBox.square(
                        dimension: 16, child: OrchidLoadingIndicator())),
          );
        },
      );
}

/// Build the network fallback only if no local image is available.
class DownloadCover extends StatelessWidget {
  final Downloads store;
  final SavedSong song;
  final Widget fallback;
  final double size;
  final double radius;
  const DownloadCover(
    this.store,
    this.song, {
    super.key,
    required this.fallback,
    this.size = 44,
    this.radius = 7,
  });
  DownloadCover.track(
    this.store,
    TrackResult track, {
    super.key,
    required this.fallback,
    this.size = 44,
    this.radius = 7,
  }) : song = Downloads.songOf(track);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final file = store.artworkFor(song);
          if (file == null) return fallback;
          return ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: Image.file(file,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => fallback));
        },
      );
}
