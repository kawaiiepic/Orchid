import '../widgets/feature_artwork.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import '../widgets/segments.dart';
import '../widgets/shell_scope.dart';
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
  static const _presets = [
    ('Pop', 'Genre', Color(0xFFFA2D48)),
    ('Party', 'Activity', Color(0xFF1C54F2)),
    ('Country', 'Genre', Color(0xFFE08A00)),
    ('Latin', 'Genre', Color(0xFFE23C93)),
    ('Rock', 'Genre', Color(0xFF3A3A3C)),
    ('Chill', 'Mood', Color(0xFF1E8CFA)),
  ];
  String type = 'Genre';
  String? choice;
  String? _choiceType;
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

  Future<void> _start(String selected, [String? from]) async {
    final requestedType = from ?? type;
    // The queue can request another batch after this tab has been disposed.
    final account = widget.account;
    final id = ++generation;
    setState(() {
      choice = selected;
      _choiceType = requestedType;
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

  /// Station badges: a plain tile with the name set as its logo.
  Widget _presetGrid(BuildContext context, bool mobile) =>
      LayoutBuilder(builder: (context, box) {
        const gap = 10.0;
        final columns = mobile ? 3 : 6;
        final side = (box.maxWidth - gap * (columns - 1)) / columns;
        final scheme = Theme.of(context).colorScheme;
        final light = OrchidStyle.isPaper(context);
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final (name, from, tint) in _presets)
            Semantics(
                button: true,
                label: 'Play $name station',
                excludeSemantics: true,
                onTap: loading ? null : () => _start(name, from),
                child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                        onTap: loading ? null : () => _start(name, from),
                        child: Container(
                            width: side,
                            height: side,
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                                color: light
                                    ? const Color(0xFFFBFBFC)
                                    : scheme.muted,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                    color: scheme.foreground
                                        .withValues(alpha: .07),
                                    width: .8)),
                            child: Column(children: [
                              Expanded(
                                  child: Center(
                                      child: loading &&
                                              choice == name &&
                                              _choiceType == from
                                          ? const OrchidLoadingIndicator()
                                          : FittedBox(
                                              child: Text(name.toUpperCase(),
                                                  style: TextStyle(
                                                      fontSize: 30,
                                                      height: 1,
                                                      letterSpacing: -1.6,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      fontStyle: FontStyle
                                                          .italic,
                                                      color: light
                                                          ? tint
                                                          : Color.lerp(
                                                              tint,
                                                              const Color(
                                                                  0xFFFFFFFF),
                                                              .22)))))),
                              Text('orchid radio',
                                  maxLines: 1,
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.foreground
                                          .withValues(alpha: .75))),
                            ]))))),
        ]);
      });

  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.sizeOf(context).width < 850;
    final edge = mobile ? 16.0 : 28.0;
    final stations = choices[type]!;
    final featured = loading && choice != null && _choiceType == type
        ? choice!
        : stations[
            DateTime.now().toUtc().difference(DateTime.utc(2020)).inDays %
                stations.length];
    return ListView(
        padding: EdgeInsets.fromLTRB(
            edge,
            (mobile ? 6 : edge) + MediaQuery.paddingOf(context).top,
            edge,
            (mobile ? 24 : 126) + OrchidStyle.iosDockClearance(context)),
        children: [
          const RootHeader('Radio'),
          const SizedBox(height: 14),
          _presetGrid(context, mobile),
          const SizedBox(height: 26),
          const OrchidSectionHeader(title: 'On Air Now'),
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
                    onPressed: choice == null
                        ? null : () => _start(choice!, _choiceType),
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
          Align(
              alignment: Alignment.centerLeft,
              child: OrchidSegments(
                  labels: choices.keys.toList(),
                  selected: type,
                  expand: mobile,
                  onSelect: _changeType)),
          const SizedBox(height: 14),
          MusicCategoryGrid(
              labels: choices[type]!,
              busy: loading && _choiceType == type ? choice : null,
              onSelect: loading ? null : _start),
          const SizedBox(height: 20),
        ]);
  }
}
