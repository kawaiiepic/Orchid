import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../widgets/browse_spotlight.dart';
import '../widgets/playlist_artwork.dart';
import '../widgets/browse_refresh_list.dart';
import '../widgets/download_status.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

import '../services/orchid_account.dart';
import '../services/player_service.dart';
import '../services/music_library.dart';
import '../services/addon_service.dart';
import '../models/addon.dart';
import 'music_detail_pages.dart';
import '../widgets/orchid_hover_zoom.dart';
import '../widgets/orchid_style.dart';
import '../widgets/artist_artwork.dart';
import '../widgets/apple_cover.dart';
import '../widgets/song_context_menu.dart';
import '../widgets/recommendation_shelf.dart';
import '../widgets/top_pick_card.dart';
import '../widgets/track_duration.dart';

class OrchidHomeScreen extends StatefulWidget {
  final Widget header;
  final PlayerService player;
  final MusicLibrary library;
  final AddonService addonService;
  final List<InstalledAddon> addons;
  final OrchidAccount account;
  final VoidCallback openExplore;
  final ValueChanged<String> openPlaylist;
  final ScrollController scrollController;
  final VoidCallback openReplay;
  final VoidCallback openRadio;
  final VoidCallback openTopSongs;
  final VoidCallback openMixBuilder;
  final VoidCallback openProfile;

  const OrchidHomeScreen({
    super.key,
    required this.header,
    required this.player,
    required this.library,
    required this.addonService,
    required this.addons,
    required this.account,
    required this.openExplore,
    required this.openPlaylist,
    required this.scrollController,
    required this.openReplay,
    required this.openRadio,
    required this.openTopSongs,
    required this.openMixBuilder,
    required this.openProfile,
  });

  @override
  State<OrchidHomeScreen> createState() => _OrchidHomeScreenState();
}

class _OrchidHomeScreenState extends State<OrchidHomeScreen> {
  Map<String, dynamic>? _history;
  Map<String, dynamic>? _monthlyStats;
  DateTime? _monthlyPeriod;
  List<List<SavedSong>> _homeMixes = [];
  bool _loading = false;
  String? _error;
  String? _homeAccount;
  bool _recentAsList = false;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    widget.account.addListener(_accountChanged);
    widget.account.listeningRevision.addListener(_listeningChanged);
    _accountChanged();
  }

  @override
  void didUpdateWidget(covariant OrchidHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account != widget.account) {
      oldWidget.account.removeListener(_accountChanged);
      oldWidget.account.listeningRevision.removeListener(_listeningChanged);
      widget.account.addListener(_accountChanged);
      widget.account.listeningRevision.addListener(_listeningChanged);
      _accountChanged();
    }
  }

  void _listeningChanged() {
    if(widget.account.signedIn) _refresh();
  }

  void _accountChanged() {
    final user = widget.account.signedIn
        ? (widget.account.email ?? widget.account.username)
        : null;
    if (_homeAccount == user) return;
    _homeAccount = user;
    _requestId++;
    _history = null;
    _monthlyStats = null;
    _monthlyPeriod = null;
    _homeMixes = [];
    _error = null;
    if (user != null) {
      _refresh();
    } else if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    if (!widget.account.signedIn) return;
    final requestId = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // All home metadata comes from Orchid history and Apple Music charts.
      // Last.fm is only used to scrobble, never as a UI catalog.
      final result = await widget.account.orchidHome();
      if (!mounted || requestId != _requestId) return;
      setState(() => _history = result);
      // Load this month's personal listening metrics independently of Home.
      _loadMonthlyStats(requestId);
      // The home cards show the same D1-generated mixes as the detail page.
      _loadHomeMixes(requestId);
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadMonthlyStats(int requestId) async {
    final now = DateTime.now();
    try {
      final response = await widget.account.replay(
        year: now.year, month: now.month);
      if (!mounted || requestId != _requestId) return;
      final raw = response['stats'];
      setState(() {
        _monthlyPeriod = now;
        _monthlyStats = raw is Map
          ? Map<String, dynamic>.from(raw)
          : <String, dynamic>{};
      });
    } catch (error) {
      debugPrint('[Orchid Home] Monthly listening stats unavailable: $error');
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _monthlyPeriod = now;
        _monthlyStats = null;
      });
    }
  }

  Widget _monthlyListening() {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    final period = _monthlyPeriod ?? DateTime.now();
    final header = '${months[period.month - 1]} ${period.year}';
    final stats = _monthlyStats;
    if (stats == null) {
      return Text(
        _loading ? 'Loading this month’s listening…'
          : 'This month’s listening data is unavailable.',
        style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.mutedForeground),
      );
    }
    final plays = _count(stats['plays']);
    final songs = _count(stats['songs']);
    final artists = _count(stats['artists']);
    final seconds = (stats['seconds'] as num?)?.toInt() ?? 0;
    final hours = (seconds / 3600).toStringAsFixed(1);
    return Wrap(
      spacing: 20,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(header).semiBold(),
        for (final value in ['$plays plays', '$songs songs', '$artists artists', '$hours hours'])
          Text(value).small(),
      ],
    );
  }

  Future<void> _loadHomeMixes(int requestId) async {
    try {
      final response=await widget.account.dailyMixes();
      if(!mounted||requestId!=_requestId)return;
      final raw=response['mixes'];
      if(raw is! List)return;
      setState(() => _homeMixes=raw.map((mix) {
        if(mix is! Map||mix['tracks'] is! List)return <SavedSong>[];
        return (mix['tracks'] as List).whereType<Map>().map((song) =>
          SavedSong(
            (song['title']??'').toString(),
            (song['artist']??'').toString(),
            album:song['album']?.toString(),
            artwork:song['image']?.toString(),
            duration:song['duration'] is num
              ? (song['duration'] as num).toInt() : null,
          ),
        ).where((song)=>song.title.isNotEmpty&&song.artist.isNotEmpty).toList();
      }).toList());
    }catch(error){
      debugPrint('[Orchid Home] Daily Mix preview unavailable: $error');
    }
  }

  @override
  void dispose() {
    widget.account.removeListener(_accountChanged);
    widget.account.listeningRevision.removeListener(_listeningChanged);
    super.dispose();
  }

  List<Map<String, dynamic>> _items(String key) {
    final raw = _history?[key];
    if (raw is! List) return [];
    return raw.whereType<Map>().map((v) => Map<String, dynamic>.from(v)).toList();
  }

  /// Last.fm may report the same song repeatedly. Keep the most recent
  /// occurrence while preserving listening-order and now-playing metadata.
  List<Map<String, dynamic>> _uniqueRecent() {
    final seen = <String>{};
    return _items('recent').where((track) {
      String norm(Object? value) => (value ?? '').toString()
          .toLowerCase()
          // Collapse common Last.fm edition labels, but leave live/acoustic
          // performances distinct from the studio recording.
          .replaceAll(RegExp(
              r'\s*[\(\[]?(?:\d{4}\s+)?remaster(?:ed)?(?:\s+\d{4})?[\)\]]?',
              caseSensitive: false), '')
          .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
          .trim();
      final key = '${norm(track['artist'])}|${norm(track['title'])}';
      return key != '|' && seen.add(key);
    }).toList();
  }



  Widget _coverTile({
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required Widget artwork,
    Widget? status,
    IconData? badge,
    double? width,
    bool desktopCircle = false,
    bool highlightCard = true,
  }) {
    final size = width ?? OrchidStyle.compact(context, 186);
    final centered = desktopCircle;
    return _clickable(onTap: onTap, highlightCard: highlightCard, child: SizedBox(
      width: size,
      child: Column(crossAxisAlignment: centered
          ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(centered ? size : 10),
          child: SizedBox.square(dimension: centered ? size * .84 : size,
            child: Stack(fit: StackFit.expand, children: [
              artwork,
              if (badge != null) Positioned(top: 8, right: 8,
                child: BrowseGlass(overArt: true, radius: 15,
                  child: SizedBox.square(dimension: 30,
                    child: Icon(badge, size: 16, color: OrchidStyle.musicText)))),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Text(title, textAlign: centered ? TextAlign.center : TextAlign.start,
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 15))),
          if (status != null) status,
        ]),
        Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: Theme.of(context).colorScheme.mutedForeground, fontSize: 13.5)),
      ]),
    ));
  }

  bool get _desktop => (kIsWeb || (
      defaultTargetPlatform != TargetPlatform.iOS &&
      defaultTargetPlatform != TargetPlatform.android)) &&
      MediaQuery.sizeOf(context).width >= 850;

  Widget _songCover(SavedSong song, double size) => DownloadCover(
    widget.addonService.downloads, song, size: size, radius: 0,
    fallback: AppleCover(artist: song.artist, name: song.title, album: song.album,
      placeholder: sleeveFallback(song.artist, song.title, song.album),
      fallbackUrl: song.artwork, size: size, radius: 0),
  );

  Widget _desktopShortcuts() => ListenableBuilder(
    listenable: widget.library,
    builder: (context, _) {
      final playlists = widget.library.visiblePlaylists.where((p) => !p.pinned);
      return LayoutBuilder(builder: (context, box) {
        final columns = box.maxWidth >= 1020 ? 4 : box.maxWidth >= 660 ? 3 : box.maxWidth >= 300 ? 2 : 1;
        const gap = 10.0;
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        Widget shortcut(String id, String label, String subtitle, SavedSong? song) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => widget.openPlaylist(id),
            child: OrchidHoverBrighten(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: ColoredBox(
                color: Theme.of(context).colorScheme.muted,
                child: SizedBox(
                  width: width,
                  height: 60,
                  child: Row(children: [
                SizedBox.square(dimension: 60,
                  child: PlaylistArtwork([if (song != null) song],
                    favorite: id == 'favorites', downloads: widget.addonService.downloads)),
                const SizedBox(width: 11),
                Expanded(child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    if (subtitle.isNotEmpty)
                      Text(subtitle, maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13,
                          color: Theme.of(context).colorScheme.mutedForeground)),
                  ],
                )),
                  const SizedBox(width: 8),
                  ]),
                ),
              ),
              ),
            ),
          );
        }
        final items = <Widget>[
          shortcut('favorites', 'Favorite Songs',
            '${widget.library.favorites.length} songs',
            widget.library.favorites.firstOrNull),
          for (final p in playlists.take(8))
            shortcut(p.id, p.name, '${p.songs.length} ${p.songs.length == 1 ? 'song' : 'songs'}',
              p.songs.firstOrNull),
        ];
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: items,
        );
      });
    },
  );

  Widget _pinnedPlaylists() => ListenableBuilder(
    listenable: widget.library,
    builder: (context, _) {
      final playlists = widget.library.visiblePlaylists.where((p) => p.pinned).toList();
      if (playlists.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          _homeInset(const OrchidSectionHeader(title: 'Pinned Playlists')),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: _inset),
            child: Row(
              children: [
                for (final playlist in playlists) ...[
                  OrchidHoverBrighten(
                    child: _coverTile(
                      highlightCard: false,
                    title: playlist.name,
                    subtitle: '${playlist.songs.length} songs',
                    badge: LucideIcons.pin,
                    artwork: PlaylistArtwork(playlist.songs, downloads: widget.addonService.downloads),
                    onTap: () => widget.openPlaylist(playlist.id),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
              ],
            ),
          ),

        ],
      );
    },
  );

  void _playHomeMix(List<SavedSong> songs) {
    final tracks = songs.map((song) => TrackResult(
      duration: song.duration,
      id: song.key,
      title: song.title,
      artist: song.artist,
      album: song.album,
      artworkUrl: song.artwork,
      sourceId: 'orchid-daily-mix',
      sourceName: 'Daily Mix',
    )).toList();
    widget.player.setAddons(widget.addons);
    widget.player.playTrack(tracks.first, fromQueue: tracks)
      .catchError((Object e) {
        debugPrint('[Orchid Home] Could not play mix: $e');
      });
  }

  /// Playable mixes first, then albums the listener keeps returning to.
  Widget _topPicks() {
    const titles = ['Favorites Mix', 'Similar Sounds', 'Discover'];
    const captions = ['Made for You', 'More to Love', 'Something New'];
    final width = _desktop ? 232.0
        : (MediaQuery.sizeOf(context).width * .62).clamp(200.0, 260.0);
    final cards = <Widget>[
      for (final (index, songs) in _homeMixes.take(titles.length).indexed)
        if (songs.isNotEmpty)
          TopPickCard(
            caption: captions[index], title: titles[index], plays: true,
            subtitle: songs.map((song) => song.artist).toSet().take(3).join(', '),
            cover: _songCover(songs.first, width), width: width,
            onTap: () => _playHomeMix(songs),
          ),
      for (final album in _items('albums').take(5))
        TopPickCard(
          caption: 'Listen Again',
          title: album['name']?.toString() ?? 'Unknown',
          subtitle: album['artist']?.toString() ?? '',
          cover: AppleCover(
            artist: album['artist']?.toString() ?? '',
            name: album['name']?.toString() ?? '', isAlbum: true,
            placeholder: sleeveFallback(album['artist']?.toString() ?? '',
              album['name']?.toString() ?? ''),
            fallbackUrl: album['image']?.toString(), size: width, radius: 0),
          width: width,
          onTap: () => _showMusicDetail(album, isAlbum: true),
        ),
    ];
    return SizedBox(
      height: TopPickCard.heightFor(width),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: _inset),
        itemCount: cards.length,
        separatorBuilder: (_, __) => SizedBox(width: _desktop ? 20 : 12),
        itemBuilder: (_, index) => cards[index],
      ),
    );
  }

  Widget _personalActions() {
    final actions = [
      ('Replay', CupertinoIcons.time, const Color(0xffCB508A), widget.openReplay),
      ('Top Songs', CupertinoIcons.chart_bar_fill, const Color(0xff7762D6), widget.openTopSongs),
      ('Radio', CupertinoIcons.antenna_radiowaves_left_right, const Color(0xff3686BA), widget.openRadio),
      ('Mix Builder', CupertinoIcons.shuffle, const Color(0xff16857A), widget.openMixBuilder),
    ];
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 760;
      final side = (box.maxWidth / 5.5).clamp(50.0, 64.0);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (label, icon, tint, action) in actions)
          Expanded(child: _clickable(onTap: action, child: Flex(
            direction: wide ? Axis.horizontal : Axis.vertical,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle,
                  gradient: LinearGradient(begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color.lerp(tint, const Color(0xffffffff), .27)!, tint])),
                child: BrowseGlass(radius: side / 2, overArt: true, tinted: true,
                  child: SizedBox.square(dimension: side,
                    child: Icon(icon, size: side * .46, color: OrchidStyle.musicText))),
              ),
              SizedBox(height: 8, width: wide ? 12 : 0),
              if (wide)
                Flexible(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)))
              else
                Text(label, textAlign: TextAlign.center, maxLines: 2,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ],
          ))),
      ]);
    });
  }

  String _count(dynamic value) {
    final number = value is num ? value : num.tryParse('$value') ?? 0;
    if (number >= 1000000) return '${(number / 1000000).toStringAsFixed(1)}m';
    if (number >= 1000) return '${(number / 1000).toStringAsFixed(1)}k';
    return number.toStringAsFixed(0);
  }

  Widget _clickable({
    required Widget child,
    required VoidCallback onTap,
    bool highlightCard = true,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // Shelves clip at their viewport. Tint rather than scaling the entire
        // card past its bounds (including the title and subtitle).
        child: highlightCard ? OrchidHoverBrighten(child: child) : child,
      ),
    );
  }

  Widget _recentRow(Map<String, dynamic> track) {
    final artist = track['artist']?.toString() ?? '';
    final title = track['title']?.toString() ?? 'Unknown track';
    final album = track['album']?.toString() ?? '';
    final image = track['image']?.toString();
    final nowPlaying = track['nowPlaying'] == true;
    final result = TrackResult(
      id: '${artist.toLowerCase()}|${title.toLowerCase()}',
      title: title,
      artist: artist,
      album: album,
      artworkUrl: image,
      sourceId: 'orchid-history',
      sourceName: 'Orchid History',
    );
    final size = _desktop ? 186.0 : OrchidStyle.compact(context, 186);
    return SongContextMenu(
      track: result,
      player: widget.player,
      library: widget.library, addonService: widget.addonService, addons: widget.addons,
      showMenuButton: _desktop,
      child: _coverTile(
        title: title,
        subtitle: artist,
        width: size,
        badge: nowPlaying ? LucideIcons.audioLines : null,
        status: DownloadStatus.track(widget.addonService.downloads, result),
        artwork: DownloadCover.track(widget.addonService.downloads, result,
          size: size, radius: 0,
          fallback: AppleCover(artist: artist, name: title, album: album,
            placeholder: sleeveFallback(artist, title, album),
            fallbackUrl: image, size: size, radius: 0),
        ),
        onTap: () {
          widget.player.setAddons(widget.addons);
          widget.player.playTrack(result).catchError((Object error) {
            debugPrint('[Orchid] Recent track playback failed: $error');
          });
        },
      ),
    );
  }

  Widget _recentCards(List<Map<String, dynamic>> tracks) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: _inset),
      child: Row(
        children: [
          for (final track in tracks) ...[
            _recentRow(track),
            SizedBox(width: _desktop ? 20 : 12),
          ],
        ],
      ),
    );
  }

  /// Dense desktop track rows, the list alternative to the artwork shelf.
  Widget _desktopSongList(List<Map<String, dynamic>> tracks) {
    final visible = tracks.take(12).toList();
    // Show two equally sized song columns on desktop, with reading order
    // moving left to right. Each cell retains its own context menu and play.
    return Column(
      children: [
        for (var index = 0; index < visible.length; index += 2) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _desktopSongRow(visible[index], index)),
              const SizedBox(width: 40),
              Expanded(
                child: index + 1 < visible.length
                    ? _desktopSongRow(visible[index + 1], index + 1)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
          if (index + 2 < visible.length)
            const SizedBox(height: 4),
        ],
      ],
    );
  }

  Widget _desktopSongRow(Map<String, dynamic> track, int index) {
    final title = track['title']?.toString() ?? 'Unknown track';
    final artist = track['artist']?.toString() ?? 'Unknown artist';
    final album = track['album']?.toString();
    final image = track['image']?.toString();
    final seconds = track['duration'] is num
        ? (track['duration'] as num).toInt()
        : int.tryParse(track['duration']?.toString() ?? '');
    final duration = trackDurationLabel(seconds);
    final song = TrackResult(
      id: '${artist.toLowerCase()}|${title.toLowerCase()}',
      title: title,
      artist: artist,
      album: album,
      artworkUrl: image,
      duration: seconds,
      sourceId: 'orchid-history',
      sourceName: 'Orchid History',
    );
    return SongContextMenu(
      track: song,
      player: widget.player,
      library: widget.library, addonService: widget.addonService, addons: widget.addons,
      showMenuButton: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            widget.player.setAddons(widget.addons);
            widget.player.playTrack(song).catchError((Object error) {
              debugPrint('[Orchid] Song playback failed: $error');
            });
          },
          child: OrchidHoverSurface(
            child: Container(
              height: 60,
            padding: const EdgeInsets.fromLTRB(5, 0, 45, 0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              SizedBox(
                width: 24,
                child: Text('${index + 1}',
                  style: TextStyle(color: Theme.of(context).colorScheme.mutedForeground,
                    fontSize: 12)),
              ),
              DownloadCover.track(widget.addonService.downloads, song,
                size: 44, radius: 6,
                fallback: AppleCover(artist: artist, name: title, album: album,
            placeholder: sleeveFallback(artist, title, album),
                  fallbackUrl: image, size: 44, radius: 6),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 4,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Theme.of(context).colorScheme.foreground,
                        fontWeight: FontWeight.w600, fontSize: 15)),
                    const SizedBox(height: 3),
                    Text(artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Theme.of(context).colorScheme.mutedForeground,
                        fontSize: 13)),
                  ],
                ),
              ),
              DownloadStatus.track(widget.addonService.downloads, song),
              const SizedBox(width: 8),
              SizedBox(
                width: 40,
                child: Text(duration ?? '—', textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 11, color: Theme.of(context).colorScheme.mutedForeground)),
              ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  void _showMusicDetail(Map<String, dynamic> item, {required bool isAlbum}) {
    if (isAlbum) {
      openAlbumPage(context,
        artist: item['artist']?.toString() ?? '',
        album: item['name']?.toString() ?? '',
        artwork: item['image']?.toString(),
        player: widget.player,
        addonService: widget.addonService,
        addons: widget.addons,
        library: widget.library);
    } else {
      openArtistPage(context,
        account: widget.account,
        artist: item['name']?.toString() ?? '',
        artwork: item['image']?.toString(),
        player: widget.player,
        addonService: widget.addonService,
        addons: widget.addons,
        library: widget.library);
    }
  }

  Widget _topCard(Map<String, dynamic> item, {required bool isAlbum}) {
    final title = item['name']?.toString() ?? 'Unknown';
    final artist = item['artist']?.toString() ?? '';
    final size = OrchidStyle.compact(context, 186);
    return _coverTile(
      title: title,
      subtitle: isAlbum ? artist : '${_count(item['plays'])} plays',
      width: size,
      desktopCircle: !isAlbum,
      artwork: isAlbum
          ? AppleCover(
              artist: artist,
              name: title,
              isAlbum: true,
              placeholder: sleeveFallback(artist, title),
              fallbackUrl: item['image']?.toString(),
              size: size,
              radius: 0,
            )
          : ArtistArtwork(
              artist: title,
              size: size,
              fallbackUrl: item['image']?.toString(),
              radius: 0,
            ),
      onTap: () => _showMusicDetail(item, isAlbum: isAlbum),
    );
  }

  Widget _horizontalItems(List<Map<String, dynamic>> items, {required bool albums}) {
    if (items.isEmpty) {
      return const Text('Nothing here yet.').muted();
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: _inset),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final item in items) ...[
            _topCard(item, isAlbum: albums),
            SizedBox(width: _desktop ? 20 : 16),
          ],
        ],
      ),
    );
  }

  /// Shelves scroll to the window edge; everything else lines up with them.
  double get _inset => _desktop ? 28 : 16;

  Widget _homeInset(Widget child) => Padding(
        padding: EdgeInsets.symmetric(horizontal: _inset),
        child: child,
      );

  Widget _desktopSection(String title, {String? subtitle}) =>
      OrchidSectionHeader(title: title, subtitle: subtitle);

  Widget _desktopHome() {
    final gap = SizedBox(height: _desktop ? 31 : 24);
    final recent = _uniqueRecent();
    return BrowseRefreshList(
      onRefresh: _refresh,
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(0, _desktop ? 28 : 12, 0,
        _desktop ? 120 : OrchidStyle.iosDockClearance(context)),
      children: [
        _homeInset(widget.header),
        if (_homeMixes.take(3).any((mix) => mix.isNotEmpty) ||
            _items('albums').isNotEmpty) ...[
          _homeInset(_desktopSection('Top Picks for You')),
          _topPicks(),
          gap,
        ],
        if (recent.isNotEmpty) ...[
          _homeInset(OrchidSectionHeader(
            title: 'Recently Played',
            trailing: !_desktop ? null : IconButton.ghost(
              onPressed: () => setState(() => _recentAsList = !_recentAsList),
              icon: Icon(
                _recentAsList ? CupertinoIcons.square_grid_2x2
                    : CupertinoIcons.list_bullet,
                size: 18,
                semanticLabel: _recentAsList ? 'Show as covers' : 'Show as list'),
            ),
          )),
          if (_desktop && _recentAsList)
            _homeInset(_desktopSongList(recent))
          else
            _recentCards(recent.take(20).toList()),
          gap,
        ],
        _homeInset(_desktopSection('Made For You')),
        _homeInset(_personalActions()),
        gap,
        if (_homeAccount != null) ...[
          _homeInset(RecommendationShelf(
            listener: _homeAccount!,
            account: widget.account,
            library: widget.library,
            player: widget.player,
            addonService: widget.addonService,
            addons: widget.addons,
            history: _history,
            mixes: _homeMixes,
            loading: _loading,
          )),
        ],
        _pinnedPlaylists(),
        gap,
        _homeInset(_desktopSection('Playlists')),
        _homeInset(_desktopShortcuts()),
        gap,
        if (_items('featuredAlbums').isNotEmpty) ...[
          _homeInset(_desktopSection('Featured Albums')),
          _horizontalItems(_items('featuredAlbums'), albums: true),
          gap,
        ],
        if (_items('artists').isNotEmpty) ...[
          _homeInset(_desktopSection('Your Top Artists')),
          _horizontalItems(_items('artists'), albums: false),
          gap,
        ],
        if (_items('albums').isNotEmpty) ...[
          _homeInset(_desktopSection('Your Top Albums')),
          _horizontalItems(_items('albums'), albums: true),
          gap,
        ],
        if (_history != null) ...[
          _homeInset(_desktopSection('This Month’s Listening')),
          _homeInset(_monthlyListening()),
          gap,
        ],
        if (_error != null) ...[
          _homeInset(Text(_error!, style: TextStyle(
            color: Theme.of(context).colorScheme.mutedForeground, fontSize: 14))),
          const SizedBox(height: 12),
          _homeInset(Align(alignment: Alignment.centerLeft,
            child: OutlineButton(
              onPressed: _refresh, child: const Text('Try again')))),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => _desktopHome();
}
