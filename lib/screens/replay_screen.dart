import '../widgets/browse_spotlight.dart' show sleeveFallback;
import 'package:flutter/cupertino.dart' as cu;
import '../widgets/feature_artwork.dart';
import '../services/downloads.dart';
import '../services/music_library.dart';
import '../widgets/download_status.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import '../widgets/orchid_adaptive_controls.dart';

import '../services/orchid_account.dart';
import '../widgets/orchid_style.dart';
import '../widgets/apple_cover.dart';
import '../widgets/artist_artwork.dart';

/// Replay is based on Orchid's own recorded listens, not Last.fm totals.
class ReplayScreen extends StatefulWidget {
  final OrchidAccount account;
  final Downloads? downloads;
  const ReplayScreen({super.key, required this.account, this.downloads});

  @override
  State<ReplayScreen> createState() => _ReplayScreenState();
}

class _ReplayScreenState extends State<ReplayScreen> {
  static const months = [
    'Year',
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December'
  ];
  late int year;
  late int month;
  Map<String, dynamic>? data;
  bool loading = true;
  String? error;
  int request = 0;
  List<String> availablePeriods = [];

  @override
  void initState() {
    super.initState();
    widget.account.listeningRevision.addListener(_refresh);
    final now = DateTime.now().toUtc();
    year = now.year;
    month = now.month;
    _load();
  }

  @override
  void dispose() {
    widget.account.listeningRevision.removeListener(_refresh);
    request++;
    super.dispose();
  }

  void _refresh() => _load(background: true);

  Future<void> _load({bool background = false}) async {
    final id = ++request;
    setState(() {
      loading = !background || data == null;
      error = null;
    });
    try {
      final result = await widget.account.replay(year: year, month: month);
      if (!mounted || id != request) return;
      final raw = result['periods'];
      final periods = raw is List
          ? raw.map((item) => item.toString()).toList()
          : <String>[];
      final selectedPeriod = '$year-${month.toString().padLeft(2, '0')}';
      if (month != 0 &&
          periods.isNotEmpty &&
          !periods.contains(selectedPeriod)) {
        final sorted = periods
            .where((p) => RegExp(r'^[0-9]{4}-[0-9]{2}$').hasMatch(p))
            .toList()
          ..sort();
        if (sorted.isNotEmpty) {
          final sameYear = sorted.where((p) => p.startsWith('$year-')).toList();
          final latest =
              (sameYear.isNotEmpty ? sameYear.last : sorted.last).split('-');
          year = int.parse(latest[0]);
          month = int.parse(latest[1]);
          availablePeriods = periods;
          _load();
          return;
        }
      }
      setState(() {
        availablePeriods = periods;
        data = result;
        loading = false;
      });
    } catch (e) {
      if (!mounted || id != request) return;
      setState(() {
        error = e.toString().replaceFirst('Exception: ', '');
        loading = false;
      });
    }
  }

  void _select(int y, int m) {
    if (y == year && m == month) return;
    year = y;
    month = m;
    _load();
  }

  int _number(Object? value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;
  String _format(int n) => n
      .toString()
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  Map<String, dynamic> _map(Object? item) =>
      item is Map ? Map<String, dynamic>.from(item) : <String, dynamic>{};
  List<Map<String, dynamic>> _items(String key) {
    final value = data?[key];
    return value is List
        ? value
            .whereType<Map>()
            .map((v) => Map<String, dynamic>.from(v))
            .toList()
        : [];
  }

  Widget _metric(double width, String title, String number, IconData icon) {
    final colors = Theme.of(context).colorScheme;
    final card = Container(
      width: width,
      decoration: OrchidStyle.isIOS
          ? null
          : BoxDecoration(
              color: colors.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border)),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: colors.primary),
        const SizedBox(height: 10),
        FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(number,
                style: const TextStyle(
                    fontSize: 26, fontWeight: FontWeight.w700))),
        Text(title).small().muted(),
      ]),
    );
    return OrchidStyle.isIOS ? OrchidGlassPanel(radius: 20, child: card) : card;
  }

  Widget _ranking(String title, List<Map<String, dynamic>> items,
      {bool artists = false, bool albums = false, bool genres = false}) {
    if (items.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title).large().semiBold(),
          const SizedBox(height: 8),
          const Text('No listening data for this period.').muted(),
          const SizedBox(height: 24),
        ],
      );
    }
    Widget artwork(Map<String, dynamic> item, double size) {
      final name = (item['name'] ?? 'Unknown').toString();
      final artist = (item['artist'] ?? name).toString();
      if (artists) {
        return ClipOval(
            child: ArtistArtwork(artist: name, size: size, radius: size / 2));
      }
      if (genres) {
        return SizedBox(
            width: size,
            height: size,
            child: ColoredBox(
                color: const Color(0x3C674D88),
                child: Icon(LucideIcons.audioLines,
                    color: OrchidStyle.accentSoft, size: size * .4)));
      }
      return AppleCover(
        artist: artist,
        name: name,
        isAlbum: albums,
        placeholder: sleeveFallback(artist, name, item['album']?.toString()),
        fallbackUrl: item['image']?.toString(),
        size: size,
        radius: albums ? 10 : 7,
      );
    }

    SavedSong song(Map<String, dynamic> item) => SavedSong(
        item['name']?.toString() ?? '', item['artist']?.toString() ?? '',
        album: item['album']?.toString());
    final store = widget.downloads;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      OrchidSectionHeader(title: title),
      if (artists || albums)
        SizedBox(
            height: 190,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (var i = 0; i < items.length; i++)
                  SizedBox(
                      width: 146,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 14),
                        child: Column(
                          crossAxisAlignment: artists
                              ? CrossAxisAlignment.center
                              : CrossAxisAlignment.start,
                          children: [
                            artwork(items[i], 118),
                            const SizedBox(height: 7),
                            Text(items[i]['name']?.toString() ?? 'Unknown',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: artists
                                        ? TextAlign.center
                                        : TextAlign.start)
                                .semiBold(),
                            if (albums)
                              Text((items[i]['artist'] ?? '').toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
 style: const TextStyle(fontSize: 14))
                                  .small()
                                  .muted(),
                            Text('${_format(_number(items[i]['plays']))} plays',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: artists
                                        ? TextAlign.center
                                        : TextAlign.start)
                                .xSmall()
                                .muted(),
                          ],
                        ),
                      )),
              ],
            ))
      else
        Column(children: [
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                SizedBox(width: 28, child: Text('${i + 1}').small().muted()),
                if (!genres && store != null)
                  DownloadCover(store, song(items[i]),
                      size: 42, fallback: artwork(items[i], 42))
                else
                  artwork(items[i], 42),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text((items[i]['name'] ?? 'Unknown').toString(),
                            maxLines: 1, overflow: TextOverflow.ellipsis)
                        .semiBold(),
                    if (!genres)
                      Text((items[i]['artist'] ?? '').toString(),
                              maxLines: 1, overflow: TextOverflow.ellipsis,
 style: const TextStyle(fontSize: 14))
                          .small()
                          .muted(),
                  ],
                )),
                const SizedBox(width: 8),
                if (!genres && store != null)
                  DownloadStatus(store, song(items[i])),
                Text('${_format(_number(items[i]['plays']))} plays', style: const TextStyle(fontSize: 14))
                    .small()
                    .muted(),
              ]),
            ),
        ]),
      const SizedBox(height: 24),
    ]);
  }

  Future<void> _pickPeriod(List<int> years) async {
    final options = <(int, int)>[
      for (final y in years) ...[
        (y, 0),
        for (int m = 12; m > 0; m--)
          if (availablePeriods.contains('$y-${m.toString().padLeft(2, '0')}'))
            (y, m),
      ],
    ];
    final picked = await cu.showCupertinoModalPopup<(int, int)>(
        context: context,
        builder: (context) => cu.CupertinoActionSheet(
              title: const Text('Listening period'),
              actions: [
                for (final (y, m) in options)
                  cu.CupertinoActionSheetAction(
                      isDefaultAction: year == y && month == m,
                      onPressed: () => Navigator.pop(context, (y, m)),
                      child:
                          Text(m == 0 ? 'Full year · $y' : '${months[m]} $y'))
              ],
              cancelButton: cu.CupertinoActionSheetAction(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel')),
            ));
    if (mounted && picked != null) _select(picked.$1, picked.$2);
  }

  @override
  Widget build(BuildContext context) {
    final stats = _map(data?['stats']);
    final previous = _map(data?['previous']);
    final seconds = _number(stats['seconds']);
    final previousSeconds = _number(previous['seconds']);
    final difference = seconds - previousSeconds;
    final isAnnual = month == 0;
    final periods = availablePeriods;
    final years = <int>{};
    for (final period in periods) {
      final y = int.tryParse(period.split('-').first);
      if (y != null) years.add(y);
    }
    if (years.isEmpty) years.add(year);
    final sortedYears = years.toList()..sort((a, b) => b.compareTo(a));
    return ListView(
        padding: EdgeInsets.fromLTRB(24, 24 + MediaQuery.paddingOf(context).top,
            24, 24 + OrchidStyle.playerClearance(context)),
        children: [
          MusicFeatureHeader(
              art: FeatureArt.replay,
              title: 'Replay',
              label: isAnnual ? '$year in music' : '${months[month]} $year'),
          const SizedBox(height: 22),
          Row(children: [
            const Expanded(
                child: Text('Listening',
                    style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.65))),
            if (periods.isNotEmpty)
              OrchidAdaptiveControls.button(
                  onPressed: () => _pickPeriod(sortedYears),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(isAnnual
                        ? '$year'
                        : '${months[month].substring(0, 3)} $year'),
                    const SizedBox(width: 6),
                    const Icon(cu.CupertinoIcons.chevron_down, size: 12),
                  ])),
          ]),
          const SizedBox(height: 14),
          if (loading)
            const Center(child: OrchidLoadingIndicator())
          else if (error != null) ...[
            Text(error!).small(),
            const SizedBox(height: 10),
            OrchidAdaptiveControls.button(
                onPressed: _load, child: const Text('Try again')),
          ] else if (_number(stats['plays']) == 0)
            const Text('Listen to music in Orchid to see your first Replay.')
                .muted()
          else ...[
            LayoutBuilder(builder: (context, bounds) {
              final columns = bounds.maxWidth >= 620 ? 4 : 2;
              final width = (bounds.maxWidth - 10 * (columns - 1)) / columns;
              return Wrap(spacing: 10, runSpacing: 10, children: [
                _metric(width, 'Total plays', _format(_number(stats['plays'])),
                    LucideIcons.play),
                _metric(width, 'Unique songs', _format(_number(stats['songs'])),
                    LucideIcons.music2),
                _metric(width, 'Unique artists',
                    _format(_number(stats['artists'])), LucideIcons.users),
                _metric(width, 'Estimated hours',
                    (seconds / 3600).toStringAsFixed(1), LucideIcons.clock),
              ]);
            }),
            if (!isAnnual && previousSeconds > 0) ...[
              const SizedBox(height: 16),
              Row(children: [
                Icon(
                    difference > 0
                        ? cu.CupertinoIcons.arrow_up_right
                        : difference < 0
                            ? cu.CupertinoIcons.arrow_down_right
                            : cu.CupertinoIcons.minus,
                    size: 18),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(difference == 0
                            ? 'Same listening time as last month'
                            : '${(difference.abs() / 3600).toStringAsFixed(1)} h ${difference > 0 ? 'more' : 'less'} than last month · ${(100 * difference.abs() / previousSeconds).toStringAsFixed(0)}%')
                        .small()),
              ]),
            ],
            const SizedBox(height: 24),
            _ranking('Top Songs', _items('topSongs')),
            if (_items('topArtists').isNotEmpty)
              _ranking('Top Artists', _items('topArtists'), artists: true),
            if (_items('topAlbums').isNotEmpty)
              _ranking('Top Albums', _items('topAlbums'), albums: true),
            if (_items('topGenres').isEmpty) ...[
              const Text('Top Genres').large().semiBold(),
              const SizedBox(height: 8),
              const Text(
                      'No genre metadata matched the tracks in this period yet.')
                  .muted(),
            ] else
              _ranking('Top Genres', _items('topGenres'), genres: true),
            const SizedBox(height: 20),
            Text('Hours are estimated from ${_number(stats['timedPlays'])} plays with track lengths. Offline plays count when synced. Dates use UTC.')
                .xSmall()
                .muted(),
            const SizedBox(height: 25),
          ],
        ]);
  }
}
