import 'dart:async';

import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'download_status.dart';
import 'browse_spotlight.dart';
import 'catalog_surfaces.dart';
import 'mobile_catalog_header.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'player_artwork_fallback.dart';
import '../models/addon.dart';
import '../services/downloads.dart';
import '../services/player_service.dart';

class DownloadList extends StatefulWidget {
  final PlayerService player;
  final String query;
  const DownloadList({super.key, required this.player, this.query = ''});

  @override
  State<DownloadList> createState() => _DownloadListState();
}

class _DownloadListState extends State<DownloadList> {
  @override
  void initState() {
    super.initState();
    final service = widget.player.addonService;
    if (service.online) unawaited(service.downloads.restoreArtwork());
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final query = widget.query;
    final store = player.addonService.downloads;
    return ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final tracks = [
            for (final song in store.songs)
              if ('${song.title} ${song.artist} ${song.album ?? ''}'
                  .toLowerCase()
                  .contains(query.trim().toLowerCase()))
                TrackResult(
                    id: downloadHash('${song.key}|${song.album}'),
                    title: song.title,
                    artist: song.artist,
                    album: song.album,
                    duration: song.duration,
                    artworkUrl: song.artwork,
                    sourceId: 'orchid-download',
                    sourceName: 'Downloaded'),
          ];
          if (tracks.isEmpty) {
            return LibraryEmptyState(
                title: store.songs.isEmpty
                    ? 'No downloads yet'
                    : 'No matching downloads',
                icon: CupertinoIcons.arrow_down_circle,
                hint: store.songs.isEmpty
                    ? 'Choose Download in a song menu to listen offline. Only save music you have permission to download.'
                    : 'Try a different title, artist, or album.');
          }
          void play(TrackResult track) {
            // PlayerService publishes the listener-facing error.
            unawaited(player
                .playTrack(track, fromQueue: tracks)
                .catchError((Object _) {}));
          }

          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BrowseGlass(
                    radius: 23,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(17, 13, 13, 13),
                      child: Row(children: [
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(
                                  '${tracks.length} ${tracks.length == 1 ? "song" : "songs"}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 19)),
                              const SizedBox(height: 3),
                              Text(
                                  '${(store.bytes / 1048576).toStringAsFixed(1)} MB on this device',
                                  style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .mutedForeground,
                                      fontSize: 14)),
                            ])),
                        const SizedBox(width: 8),
                        CatalogGlassAction(CupertinoIcons.play_fill,
                            'Play downloads', () => play(tracks.first)),
                      ]),
                    )),
                const SizedBox(height: 12),
                for (final track in tracks)
                  _DownloadRow(
                      track: track, onPlay: () => play(track), store: store),
              ]);
        });
  }
}

class _DownloadRow extends StatefulWidget {
  final TrackResult track;
  final VoidCallback onPlay;
  final Downloads store;
  _DownloadRow({required this.track, required this.onPlay, required this.store})
      : super(key: ValueKey(track.id));

  @override
  State<_DownloadRow> createState() => _DownloadRowState();
}

class _DownloadRowState extends State<_DownloadRow> {
  bool confirm = false, failed = false;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
            child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onPlay,
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(children: [
                      DownloadCover.track(widget.store, widget.track,
                          fallback: ClipRRect(
                              borderRadius: BorderRadius.circular(7),
                              child: SizedBox.square(
                                  dimension: 44,
                                  child: PlayerArtworkFallback(widget.track)))),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(widget.track.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis)
                                .semiBold(),
                            Text(
                                    failed
                                        ? 'Could not remove download'
                                        : widget.track.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis)
                                .small()
                                .muted(),
                          ])),
                    ])))),
        if (!confirm) DownloadStatus.track(widget.store, widget.track),
        if (confirm)
          Button.ghost(
              onPressed: () async {
                try {
                  await widget.store.remove(Downloads.songOf(widget.track));
                } catch (_) {
                  if (mounted) setState(() => failed = true);
                }
              },
              child: const Text('Remove')),
        IconButton.ghost(
            onPressed: () => setState(() => confirm = !confirm),
            icon: Icon(confirm ? LucideIcons.x : LucideIcons.trash2,
                size: 18,
                semanticLabel: confirm ? 'Cancel' : 'Remove download')),
      ]);
}
