import 'package:flutter/cupertino.dart' as ios;
import 'download_status.dart';
import 'dart:async';

import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../models/addon.dart';
import '../services/addon_service.dart';
import '../services/home_recommendations.dart';
import '../services/music_library.dart';
import '../services/orchid_account.dart';
import '../services/player_service.dart';
import 'apple_cover.dart';
import 'orchid_style.dart';
import 'song_context_menu.dart';

class RecommendationShelf extends StatefulWidget {
  final OrchidAccount account;
  final String listener;
  final MusicLibrary library;
  final PlayerService player;
  final AddonService addonService;
  final List<InstalledAddon> addons;
  final Map<String, dynamic>? history;
  final List<List<SavedSong>> mixes;
  final bool loading;

  RecommendationShelf({
    required this.account,
    required this.listener,
    required this.library,
    required this.player,
    required this.addonService,
    required this.addons,
    required this.history,
    required this.mixes,
    required this.loading,
  }) : super(key: ValueKey(listener));

  @override
  State<RecommendationShelf> createState() => _RecommendationShelfState();
}

class _RecommendationShelfState extends State<RecommendationShelf>
    with AutomaticKeepAliveClientMixin {
  final _catalog = <String, List<SavedSong>>{};
  final _pending = <String>{};
  late final _store = HiddenPicks(widget.listener);
  Set<String>? _hidden;
  List<HomePick> _picks = [];
  bool _expanded = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.library.addListener(_refresh);
    _restore();
  }

  @override
  void didUpdateWidget(RecommendationShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.library != oldWidget.library) {
      oldWidget.library.removeListener(_refresh);
      widget.library.addListener(_refresh);
    }
    if (widget.history != oldWidget.history) {
      _catalog.removeWhere((_, songs) => songs.isEmpty);
    }
    if (widget.history != oldWidget.history ||
        widget.mixes != oldWidget.mixes ||
        widget.library != oldWidget.library) {
      _refresh();
    }
  }

  @override
  void dispose() {
    widget.library.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _restore() async {
    try {
      _hidden = await _store.load();
    } catch (_) {
      _hidden = {};
    }
    if (mounted) _refresh();
  }

  Future<void> _loadArtist(String artist) async {
    try {
      final data = await widget.account.searchAppleCatalog(artist);
      if (!mounted) return;
      _catalog[artist] = homeSongs(data['tracks'])
          .where((song) => song.artist.toLowerCase() == artist.toLowerCase())
          .take(20)
          .toList();
    } catch (_) {
      // Retry on the next Home refresh, never in an immediate retry loop.
      if (!mounted) return;
      _catalog[artist] = [];
    } finally {
      _pending.remove(artist);
    }
    if (mounted) _refresh();
  }

  void _refresh() {
    if (_hidden == null) return;
    final profile = HomeRecommendations(widget.library, widget.history);
    final seeds = profile.seeds.toList();
    for (final artist in seeds) {
      if (!_catalog.containsKey(artist) && _pending.add(artist)) {
        unawaited(_loadArtist(artist));
      }
    }
    final next = profile.rank(
      charts: homeSongs(widget.history?['charts']),
      mixes: widget.mixes.expand((mix) => mix),
      catalog:
          seeds.expand((artist) => _catalog[artist] ?? const <SavedSong>[]),
      hidden: _hidden!,
    );
    setState(() => _picks = next);
  }

  Future<void> _changeHidden(SavedSong? song) async {
    final hidden = _hidden!;
    if (song == null) {
      if (hidden.isEmpty) return;
      hidden.remove(hidden.last);
    } else {
      hidden.add(pickKey(song));
    }
    _refresh();
    try {
      await _store.save(hidden);
    } catch (_) {
      debugPrint('[Orchid Home] Recommendation feedback could not be saved');
    }
  }

  TrackResult _track(SavedSong song) => TrackResult(
        id: pickKey(song),
        artist: song.artist,
        title: song.title,
        artworkUrl: song.artwork,
        album: song.album,
        duration: song.duration,
        sourceId: 'orchid-recommendations',
        sourceName: 'Picked for You',
      );

  Future<void> _play(int index) async {
    final queue = _picks.map((pick) => _track(pick.song)).toList();
    widget.player.setAddons(widget.addons);
    try {
      await widget.player.playTrack(queue[index], fromQueue: queue);
    } catch (_) {
      debugPrint('[Orchid Home] Recommendation playback failed');
    }
  }

  Widget _row(int index) {
    final pick = _picks[index];
    final song = pick.song;
    final muted = Theme.of(context).colorScheme.mutedForeground;
    return SongContextMenu(
      key: ValueKey(pickKey(song)),
      track: _track(song),
      player: widget.player,
      library: widget.library,
      addonService: widget.addonService,
      addons: widget.addons,
      child: Padding(
        padding: const EdgeInsets.only(right: 40),
        child: Row(children: [
          Expanded(
              child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _play(index),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                DownloadCover(
                  widget.addonService.downloads,
                  song,
                  size: 54,
                  radius: 8,
                  fallback: AppleCover(
                      artist: song.artist,
                      name: song.title,
                      album: song.album,
                      fallbackUrl: song.artwork,
                      size: 54,
                      radius: 8),
                ),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                    Text(song.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: muted)),
                    Text(pick.reason,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.primary)),
                  ],
                )),
              ]),
            ),
          )),
          DownloadStatus(widget.addonService.downloads, song),
          if (OrchidStyle.isIOS)
            ios.CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () => _changeHidden(song),
              child: Icon(ios.CupertinoIcons.minus_circle,
                  size: 20,
                  color: muted,
                  semanticLabel: 'Hide ${song.title} from recommendations'),
            )
          else
            IconButton.ghost(
              onPressed: () => _changeHidden(song),
              icon: Icon(LucideIcons.circleMinus,
                  size: 18,
                  color: muted,
                  semanticLabel: 'Hide ${song.title} from recommendations'),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final hasHidden = _hidden?.isNotEmpty ?? false;
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 720;
      final count =
          _expanded ? _picks.length : _picks.length.clamp(0, wide ? 8 : 4);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OrchidSectionHeader(
          title: 'Picked for You',
          trailing: _picks.isEmpty
              ? null
              : OrchidStyle.isIOS
                  ? ios.CupertinoButton.tinted(
                      color: Theme.of(context).colorScheme.primary,
                      sizeStyle: ios.CupertinoButtonSize.medium,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      onPressed: () => _play(0),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(ios.CupertinoIcons.play_fill,
                            size: 14,
                            color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 6),
                        Text('Play all',
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.primary)),
                      ]),
                    )
                  : GhostButton(
                      onPressed: () => _play(0),
                      child:
                          const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(LucideIcons.play, size: 14),
                        SizedBox(width: 6),
                        Text('Play all'),
                      ]),
                    ),
        ),
        if (_picks.isEmpty)
          Text(widget.loading || _hidden == null || _pending.isNotEmpty
                  ? 'Finding music for you…'
                  : hasHidden
                      ? 'No more suggestions right now.'
                      : 'Play a few songs or favorite an artist to get suggestions.')
              .muted(),
        for (var i = 0; i < count; i += wide ? 2 : 1)
          if (wide)
            Row(children: [
              Expanded(child: _row(i)),
              const SizedBox(width: 28),
              Expanded(
                  child: i + 1 < count ? _row(i + 1) : const SizedBox.shrink()),
            ])
          else
            _row(i),
        if (hasHidden || _picks.length > count || _expanded)
          Wrap(alignment: WrapAlignment.spaceBetween, children: [
            if (_picks.length > count || _expanded)
              GhostButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  child: Text(
                      _expanded ? 'Show less' : 'Show all (${_picks.length})')),
            if (hasHidden)
              GhostButton(
                  onPressed: () => _changeHidden(null),
                  child: const Text('Undo last hide')),
          ]),
      ]);
    });
  }
}
