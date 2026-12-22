import '../widgets/feature_artwork.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import '../widgets/orchid_adaptive_controls.dart';
import '../models/addon.dart';
import '../services/orchid_account.dart';
import '../services/player_service.dart';
import '../widgets/orchid_style.dart';
import '../widgets/music_category_grid.dart';

class RadioScreen extends StatefulWidget {
  final OrchidAccount account;
  final PlayerService player;
  final List<InstalledAddon> addons;
  const RadioScreen(
      {super.key,
      required this.account,
      required this.player,
      required this.addons});
  @override
  State<RadioScreen> createState() => _RadioScreenState();
}

class _RadioScreenState extends State<RadioScreen> {
  static const choices = <String, List<String>>{
    'Genre': MusicCategoryGrid.genres,
    'Mood': [
      'Happy',
      'Chill',
      'Focus',
      'Melancholy',
      'Energetic',
      'Romantic',
      'Dreamy'
    ],
    'Era': ['1960s', '1970s', '1980s', '1990s', '2000s', '2010s', '2020s'],
    'Activity': [
      'Workout',
      'Study',
      'Driving',
      'Sleeping',
      'Gaming',
      'Party',
      'Relaxing'
    ],
  };
  String type = 'Genre';
  String? choice;
  String? _station;
  void _changeType(String value) {
    if (type == value) return;
    setState(() {
      generation++;
      type = value;
      loading = false;
      choice = null;
      error = null;
    });
  }

  bool loading = false;
  String? error;
  int generation = 0;

  @override
  void dispose() {
    generation++;
    super.dispose();
  }

  TrackResult _track(Map item) => TrackResult(
        id: (item['id'] ?? '${item['artist']}|${item['title']}').toString(),
        title: (item['title'] ?? '').toString(),
        artist: (item['artist'] ?? '').toString(),
        album: item['album']?.toString(),
        artworkUrl: item['image']?.toString(),
        duration:
            item['duration'] is num ? (item['duration'] as num).toInt() : null,
        genres: item['genres'] is List
            ? (item['genres'] as List).whereType<String>().toList()
            : const [],
        sourceId: 'orchid-radio',
        sourceName: 'Radio',
      );

  Future<void> _start(String selected) async {
    final requestedType = type;
    // The queue can request another batch after this tab has been disposed.
    final account = widget.account;
    final id = ++generation;
    setState(() {
      choice = selected;
      loading = true;
      error = null;
    });
    int offset = 0;
    final seen = <String>{};
    Future<List<TrackResult>> fetchBatch() async {
      // Search additional catalog seeds when songs have already been heard.
      for (var attempt = 0; attempt < 4; attempt++) {
        final result = await account.radioSongs(
            type: requestedType, choice: selected, offset: offset);
        offset = (result['nextOffset'] as num?)?.toInt() ?? offset + 20;
        final raw = result['songs'];
        if (raw is! List) continue;
        final tracks = <TrackResult>[];
        for (final item in raw.whereType<Map>()) {
          final track = _track(item);
          final key =
              '${track.artist.toLowerCase()}|${track.title.toLowerCase()}';
          if (track.title.isNotEmpty &&
              track.artist.isNotEmpty &&
              seen.add(key)) {
            tracks.add(track);
          }
        }
        if (tracks.isNotEmpty) return tracks;
      }
      return [];
    }

    try {
      final songs = await fetchBatch();
      if (!mounted || id != generation) return;
      if (songs.isEmpty) {
        throw StateError('No songs found for this station. Try another.');
      }
      widget.player.setAddons(widget.addons);
      await widget.player.startRadio(songs, fetchBatch);
      if (!mounted || id != generation) return;
      setState(() {
        loading = false;
        _station = selected;
      });
    } catch (e) {
      if (mounted && id == generation) {
        setState(() {
          loading = false;
          error = e is StateError
              ? e.message
              : 'Couldn’t start this station. Check your connection.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.sizeOf(context).width < 850;
    final edge = mobile ? 18.0 : 24.0;
    final stations = choices[type]!;
    final featured = loading && choice != null
        ? choice!
        : stations[
            DateTime.now().toUtc().difference(DateTime.utc(2020)).inDays %
                stations.length];
    return ListView(
        padding: EdgeInsets.fromLTRB(
            edge,
            edge + MediaQuery.paddingOf(context).top,
            edge,
            (mobile ? 24 : 126) + OrchidStyle.iosDockClearance(context)),
        children: [
          const Text('Radio', style: OrchidStyle.heading),
          const SizedBox(height: 18),
          if (mobile)
            glass.GlassTabBar.inline(
              tabs: [
                for (final label in choices.keys) glass.GlassTab(label: label)
              ],
              selectedIndex: choices.keys.toList().indexOf(type),
              onTabSelected: (index) =>
                  _changeType(choices.keys.elementAt(index)),
              barHeight: 44,
              tabPadding: EdgeInsets.zero,
              labelFontSize: 14,
              glowOpacity: .12,
              selectedLabelColor: Theme.of(context).colorScheme.primary,
              unselectedLabelColor: Theme.of(context).colorScheme.foreground,
              indicatorColor: Theme.of(context)
                  .colorScheme
                  .foreground
                  .withValues(alpha: .09),
              settings: OrchidStyle.isPaper(context)
                  ? OrchidStyle.libraryGlassSettings
                  : OrchidStyle.musicGlassSettings,
              quality: glass.GlassQuality.premium,
            )
          else
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final label in choices.keys)
                if (type == label)
                  OrchidAdaptiveControls.button(
                      prominent: true,
                      onPressed: () => _changeType(label),
                      child: Text(label))
                else
                  OrchidAdaptiveControls.button(
                      onPressed: () => _changeType(label), child: Text(label)),
            ]),
          const SizedBox(height: 16),
          MusicFeatureHeader(
              art: FeatureArt.broadcast,
              label: loading ? 'Starting station' : 'Station of the day',
              title: '$featured Radio',
              busy: loading && choice == featured,
              onPlay: loading ? null : () => _start(featured)),
          const SizedBox(height: 22),
          if (error != null) ...[
            Text(error!,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.destructive)),
            Align(
                alignment: Alignment.centerLeft,
                child: Button.ghost(
                    onPressed: choice == null ? null : () => _start(choice!),
                    child: const Text('Try again'))),
          ],
          ListenableBuilder(
              listenable: widget.player,
              builder: (context, _) {
                if (widget.player.radioNextBatch == null || loading) {
                  return const SizedBox.shrink();
                }
                return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(children: [
                      const Icon(LucideIcons.audioLines),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(_station == null
                                  ? 'Radio active'
                                  : '$_station Radio')
                              .semiBold()),
                      Button.ghost(
                          onPressed: widget.player.stopRadio,
                          child: const Text('End station')),
                    ]));
              }),
          OrchidSectionHeader(
              title: switch (type) {
            'Genre' => 'Browse by genre',
            'Mood' => 'Find your mood',
            'Era' => 'Through the decades',
            _ => 'Music for your day',
          }),
          MusicCategoryGrid(
              labels: choices[type]!,
              busy: loading ? choice : null,
              onSelect: loading ? null : _start),
          const SizedBox(height: 20),
        ]);
  }
}
