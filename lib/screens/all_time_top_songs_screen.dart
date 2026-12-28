import '../widgets/feature_artwork.dart';
import '../widgets/download_status.dart';
import '../widgets/player_artwork_fallback.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import '../widgets/orchid_adaptive_controls.dart';
import '../models/addon.dart';
import '../services/orchid_account.dart';
import '../services/player_service.dart';
import '../widgets/orchid_style.dart';

class AllTimeTopSongsScreen extends StatefulWidget {
  final OrchidAccount account;
  final PlayerService player;
  final List<InstalledAddon> addons;
  const AllTimeTopSongsScreen(
      {super.key,
      required this.account,
      required this.player,
      required this.addons});
  @override
  State<AllTimeTopSongsScreen> createState() => _AllTimeTopSongsScreenState();
}

class _AllTimeTopSongsScreenState extends State<AllTimeTopSongsScreen> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> songs = [];
  int _request = 0;
  @override
  void initState() {
    super.initState();
    widget.account.listeningRevision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.account.listeningRevision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      loading = songs.isEmpty;
      error = null;
    });
    try {
      final value = await widget.account.allTimeTopSongs();
      if (!mounted || request != _request) return;
      setState(() {
        songs = (value['songs'] as List? ?? [])
            .whereType<Map>()
            .map((v) => Map<String, dynamic>.from(v))
            .toList();
      });
    } catch (e) {
      if (mounted && request == _request) setState(() => error = e.toString());
    } finally {
      if (mounted && request == _request) setState(() => loading = false);
    }
  }

  TrackResult _track(Map<String, dynamic> item) => TrackResult(
      id: '${item['artist']}|${item['title']}',
      title: (item['title'] ?? '').toString(),
      artist: (item['artist'] ?? '').toString(),
      album: item['album']?.toString(),
      artworkUrl: item['image']?.toString(),
      sourceId: 'orchid-top-songs',
      sourceName: 'All-Time Top Songs');
  Future<void> _play(int index) async {
    final tracks = songs.map(_track).toList();
    widget.player.setAddons(widget.addons);
    try {
      await widget.player.playTrack(tracks[index], fromQueue: tracks);
    } catch (e) {
      debugPrint('[Orchid Top Songs] Playback failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
          padding: EdgeInsets.fromLTRB(
              24,
              24 + MediaQuery.paddingOf(context).top,
              24,
              (MediaQuery.sizeOf(context).width >= 850 ? 128 : 24) +
                  OrchidStyle.iosDockClearance(context)),
          children: [
            MusicFeatureHeader(
                art: FeatureArt.favorites,
                title: MediaQuery.sizeOf(context).width < 850
                    ? 'All-Time\nTop Songs'
                    : 'All-Time Top Songs',
                label: 'Made for you',
                onPlay: songs.isEmpty || error != null ? null : () => _play(0)),
            const SizedBox(height: 20),
            if (loading)
              const Center(child: OrchidLoadingIndicator())
            else if (error != null) ...[
              Text(error!).muted(),
              OrchidAdaptiveControls.button(
                  onPressed: _load, child: const Text('Retry')),
            ] else if (songs.isEmpty)
              const Text('Play a few songs to start your all-time ranking.')
                  .muted()
            else ...[
              const OrchidSectionHeader(title: 'Most Played'),
              for (var i = 0; i < songs.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GestureDetector(
                    onTap: () => _play(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(children: [
                        SizedBox(width: 30, child: Text('${i + 1}', style: TextStyle(
                            fontSize: 15, color: Theme.of(context).colorScheme.mutedForeground))),
                        DownloadCover.track(
                            widget.player.addonService.downloads, _track(songs[i]),
                            size: 46,
                            fallback: ClipRRect(
                                borderRadius: BorderRadius.circular(7),
                                child: SizedBox.square(
                                    dimension: 46,
                                    child: songs[i]['image']
                                                ?.toString()
                                                .startsWith('https://') ==
                                            true
                                        ? Image.network(
                                            songs[i]['image'].toString(),
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                PlayerArtworkFallback(
                                                    _track(songs[i])))
                                        : PlayerArtworkFallback(
                                            _track(songs[i]))))),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text((songs[i]['title'] ?? '').toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 16)),
                              Text((songs[i]['artist'] ?? '').toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
 style: const TextStyle(fontSize: 14))
                                  .small()
                                  .muted(),
                            ])),
                        const SizedBox(width: 6),
                        DownloadStatus.track(
                            widget.player.addonService.downloads,
                            _track(songs[i])),
                        Text('${songs[i]['plays']} ${songs[i]['plays'].toString() == '1' ? 'play' : 'plays'}',
                            style: const TextStyle(fontSize: 14))
                            .small()
                            .muted(),
                        const SizedBox(width: 8),
                        Icon(LucideIcons.play, size: 15, color: Theme.of(context).colorScheme.mutedForeground),
                      ]),
                    ),
                  ),
                ),
            ],
          ]);
}
