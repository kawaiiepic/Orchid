import 'dart:async';
import 'package:flutter/cupertino.dart' show CupertinoSlidingSegmentedControl;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import '../widgets/orchid_adaptive_controls.dart';

import '../models/addon.dart';
import '../services/addon_service.dart';
import '../services/music_catalog_service.dart';
import '../services/orchid_account.dart';
import '../widgets/apple_cover.dart';
import '../widgets/content_drawer.dart';
import '../services/library_search.dart';
import '../services/music_library.dart';
import '../services/player_service.dart';
import '../widgets/artist_artwork.dart';
import '../widgets/orchid_style.dart';
import '../widgets/music_category_grid.dart';
import '../widgets/mobile_catalog_header.dart';
import '../widgets/song_context_menu.dart';
import '../widgets/track_duration.dart';
import 'music_detail_pages.dart';

enum SearchCategory { all, artists, tracks, albums, playlists }

class SearchScreen extends StatefulWidget {
  final Widget header;
  final AddonService addonService;
  final OrchidAccount account;
  final PlayerService player;
  final MusicLibrary library;
  final List<InstalledAddon> addons;
  const SearchScreen({super.key, required this.header, required this.account, required this.addonService,
    required this.player, required this.library, required this.addons});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  final _searchFocus = FocusNode();
  String get _userSuffix => widget.account.downloadAccount == null
      ? '' : '_${widget.account.downloadAccount}';
  String get _catalogKey => 'orchid_recent_searches_v1$_userSuffix';
  String get _libraryKey => 'orchid_library_searches_v1$_userSuffix';
  bool _inLibrary = false;
  String get _recentKey => _inLibrary ? _libraryKey : _catalogKey;
  final _history = <String, List<String>>{};
  List<String> get _recentSearches => _history[_recentKey] ?? const [];

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_onFocusChanged);
    unawaited(_restoreSearches());
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _restoreSearches() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        for (final key in [_catalogKey, _libraryKey]) {
          _history[key] ??= preferences.getStringList(key) ?? [];
        }
      });
    } catch (error) {
      debugPrint('[Orchid Search] Recent searches unavailable: $error');
    }
  }

  Future<void> _rememberSearch(String raw) async {
    final term = raw.trim();
    if (term.isEmpty) return;
    final updated = [
      term,
      ..._recentSearches.where((item) =>
          item.toLowerCase() != term.toLowerCase()),
    ].take(12).toList();
    await _saveHistory(updated);
  }

  Future<void> _saveHistory(List<String> terms) async {
    final key = _recentKey;
    setState(() => _history[key] = terms);
    try {
      final preferences = await SharedPreferences.getInstance();
      if (terms.isEmpty) {
        await preferences.remove(key);
      } else {
        await preferences.setStringList(key, terms);
      }
    } catch (error) {
      debugPrint('[Orchid Search] Could not update recent searches: $error');
    }
  }

  Future<void> _clearSearches() => _saveHistory([]);

  void _submitSearch() {
    _searchDebounce?.cancel();
    unawaited(_rememberSearch(_controller.text));
    _searchFocus.unfocus();
    unawaited(_search());
  }

  void _selectRecent(String term) {
    _controller.value = TextEditingValue(
      text: term,
      selection: TextSelection.collapsed(offset: term.length),
    );
    _submitSearch();
  }

  SearchCategory _category = SearchCategory.all;
  List<TrackResult> _tracks = [];
  List<MusicAlbum> _albums = [];
  List<String> _artists = [];
  List<Map<String, dynamic>> _applePlaylists = [];
  bool _usingAppleCatalog = false;
  bool _searching = false;
  bool _showAllTracks = false;
  bool _showAllAlbums = false;
  bool _showAllPlaylists = false;
  Timer? _searchDebounce;
  int _generation = 0;
  String? _status;

  bool get _tracksOn => _category == SearchCategory.all ||
      _category == SearchCategory.tracks;
  bool get _albumsOn => _category == SearchCategory.all ||
      _category == SearchCategory.albums;
  bool get _artistsOn => _category == SearchCategory.all ||
      _category == SearchCategory.artists;
  bool get _playlistsOn => _category == SearchCategory.all ||
      _category == SearchCategory.playlists;
  String _norm(String s) => LibrarySearch.normalize(s);

  List<MusicPlaylist> get _playlists {
    final query = _norm(_controller.text);
    if (query.isEmpty) return [];
    return widget.library.visiblePlaylists
        .where((p) => _norm(p.name).contains(query)).toList()
      ..sort((a,b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  @override
  void dispose() {
    ++_generation;
    _searchDebounce?.cancel();
    _controller.dispose();
    _searchFocus.removeListener(_onFocusChanged);
    _searchFocus.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _searchDebounce?.cancel();
    // Invalidate in-flight results immediately, not after debounce expires.
    ++_generation;
    if (_inLibrary || value.trim().isEmpty) {
      _search();
    } else {
      _searchDebounce = Timer(const Duration(milliseconds: 600), _search);
    }
  }

  Future<void> _search() async {
    _searchDebounce?.cancel();
    final query = _controller.text.trim();
    final generation = ++_generation;
    _showAllTracks = false;
    _showAllAlbums = false;
    _showAllPlaylists = false;
    if (_inLibrary || query.isEmpty) {
      _usingAppleCatalog = false;
      setState(() { _tracks=[]; _albums=[]; _artists=[]; _applePlaylists=[];
        _searching=false; _status=null; });
      return;
    }
    setState(() { _searching=true; _status='Searching…'; });
    try {
      final data=await widget.account.searchAppleCatalog(query);
      if(!mounted || generation!=_generation)return;
      List<Map<String,dynamic>> rows(String key) {
        final value=data[key];
        if(value is! List)return [];
        return value.whereType<Map>()
            .map((item)=>Map<String,dynamic>.from(item)).toList();
      }
      final seen=<String>{};
      final tracks=<TrackResult>[];
      for(final item in rows('tracks')) {
        final title=(item['title']??'').toString();
        final artist=(item['artist']??'').toString();
        if(title.isEmpty||artist.isEmpty)continue;
        final album=item['album']?.toString();
        if(!seen.add('${_norm(artist)}|${_norm(title)}|${_norm(album??'')}'))continue;
        tracks.add(TrackResult(
          id:item['id']?.toString()??'',
          title:title,artist:artist,album:album,
          artworkUrl:item['image']?.toString(),
          duration:item['duration'] is num?(item['duration'] as num).toInt():null,
          previewUrl:item['previewUrl']?.toString(),
          shareUrl:item['url']?.toString(),
          sourceId:'apple-music',sourceName:'Apple Music',
        ));
      }
      final albums=<MusicAlbum>[];
      for(final item in rows('albums')) {
        final id=int.tryParse(item['id']?.toString()??'');
        if(id==null)continue;
        albums.add(MusicAlbum(
          id:id,title:item['title']?.toString()??'',
          artist:item['artist']?.toString()??'',
          artwork:item['image']?.toString(),
          trackCount:item['trackCount'] is num
              ?(item['trackCount'] as num).toInt():null,
        ));
      }
      final artistNames=rows('artists').map((item)=>
          item['name']?.toString().trim()??'')
          .where((name)=>name.isNotEmpty).toList();
      final seenArtists=<String>{};
      final artists=artistNames.where((name)=>
          seenArtists.add(name.toLowerCase()))
          .take(_category == SearchCategory.artists ? artistNames.length : 1)
          .toList();
      final playlists=rows('playlists');
      setState(() {
        _tracks=_tracksOn?tracks:[];
        _albums=_albumsOn?albums:[];
        _artists=_artistsOn?artists:[];
        _applePlaylists=_playlistsOn?playlists:[];
        _usingAppleCatalog=true;
        _searching=_tracksOn;
        _status=_resultStatus(searching: _searching);
      });
      if (_tracksOn) unawaited(_finishTrackSearch(query, generation, tracks));
    }catch(error) {
      if (!mounted || generation != _generation) return;
      debugPrint('[Orchid Search] Apple Music catalog error: $error');
      if (error is OrchidAuthException &&
          (error.status == 404 || error.status >= 500)) {
        try {
          final catalog=MusicCatalogService.instance;
          final fallback=await Future.wait<dynamic>([
            _tracksOn?catalog.searchTracks(query):Future.value(<TrackResult>[]),
            _albumsOn?catalog.searchAlbums(query):Future.value(<MusicAlbum>[]),
            _artistsOn?catalog.searchArtists(query):Future.value(<String>[]),
          ]);
          if(!mounted||generation!=_generation)return;
          setState(() {
            _tracks=fallback[0] as List<TrackResult>;
            _albums=fallback[1] as List<MusicAlbum>;
            final fallbackArtists=fallback[2] as List<String>;
            _artists=_category == SearchCategory.artists
                ? fallbackArtists : fallbackArtists.take(1).toList();
            _applePlaylists=[];
            _usingAppleCatalog=false;
            _searching=_tracksOn;
            _status=_resultStatus(searching: _searching);
          });
          if (_tracksOn) unawaited(_finishTrackSearch(query, generation, _tracks));
          return;
        }catch(fallbackError) {
          debugPrint('[Orchid Search] Public catalog fallback failed: $fallbackError');
        }
      }
      if(!mounted||generation!=_generation)return;
      setState(() {
        _tracks=[];
        _albums=[];
        _artists=[];
        _applePlaylists=[];
        _searching=_tracksOn;
        _status=_searching ? 'Checking other sources…' : 'Music search is temporarily unavailable. Try again.';
      });
      if (_tracksOn) unawaited(_finishTrackSearch(query, generation, [], catalogFailed: true));
    }
  }

  String _resultStatus({bool searching = false}) {
    final count = _tracks.length + _albums.length + _artists.length +
        (_playlistsOn ? _playlists.length + _applePlaylists.length : 0);
    if (count == 0) return searching ? 'Checking other sources…' : 'No results found';
    return '$count results';
  }

  Future<void> _finishTrackSearch(String query, int generation,
      List<TrackResult> catalog, {bool catalogFailed = false}) async {
    List<TrackResult> tracks = catalog;
    final rateLimited = <String>{};
    try {
      tracks = await widget.addonService.searchCatalogSongs(query, widget.addons, catalog,
        onRateLimited: rateLimited.add);
    } catch (error) {
      debugPrint('[Orchid Search] Additional sources unavailable (${error.runtimeType})');
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _tracks = tracks;
      _searching = false;
      final results = catalogFailed && tracks.isEmpty
          ? 'Music search is temporarily unavailable. Try again.'
          : _resultStatus();
      _status = rateLimited.isEmpty ? results
          : '$results · ${rateLimited.join(', ')} temporarily rate limited';
    });
  }

  void _choose(SearchCategory category) {
    // Selecting a search filter must not dismiss the text field or keyboard.
    if (!_searchFocus.hasFocus) _searchFocus.requestFocus();
    if (_category == category) return;
    setState(() => _category = category);
    _search();
  }

  void _play(TrackResult track) {
    widget.player.setAddons(widget.addons);
    widget.player.playTrack(track).catchError((Object e) {
      debugPrint('[Orchid] Cannot play search result: $e');
    });
  }

  void _playPlaylist(MusicPlaylist playlist) {
    if (playlist.songs.isEmpty) return;
    widget.player.setAddons(widget.addons);
    final tracks = playlist.songs.map((song) => TrackResult(
      id:song.key, title:song.title, artist:song.artist, duration:song.duration,
      album:song.album, artworkUrl:song.artwork,
      sourceId:'orchid-library', sourceName:'Library',
    )).toList();
    widget.player.playTrack(tracks.first, fromQueue:tracks).catchError((Object e) {
      debugPrint('[Orchid] Cannot play playlist: $e');
    });
  }

  // Search tracks use an open, comfortable list rather than glass cards.
  // Keep artist and album on separate lines for quick scanning.
  Widget _trackTile(TrackResult t) => SongContextMenu(
    track: t,
    player: widget.player,
    library: widget.library,
    addonService: widget.addonService,
    addons: widget.addons,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _play(t),
      child: Container(
        decoration: _mobileSearch ? BoxDecoration(border: Border(bottom:
          BorderSide(width: .5, color: Theme.of(context).colorScheme.border))) : null,
        padding: EdgeInsets.symmetric(horizontal: 5, vertical: _mobileSearch ? 7 : 13),
        child: Row(children: [
          if (t.sourceId == 'orchid-library')
            _savedCover(t.artworkUrl, _mobileSearch ? 48 : 58)
          else AppleCover(
            artist: t.artist,
            name: t.title,
            album: t.album,
            fallbackUrl: t.artworkUrl,
            preferredUrl: t.sourceId == 'apple-music' ? t.artworkUrl : null,
            size: _mobileSearch ? 48 : 58,
            radius: 6,
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
              const SizedBox(height: 4),
              Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.mutedForeground)),
              if (!_mobileSearch && t.album?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 3),
                Text(t.album!, maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12, color: Color(0xFFAC9EBB))),
              ],
            ],
          )),
          // SongContextMenu supplies the visible ellipsis on mobile.
          if (MediaQuery.sizeOf(context).width >= 850 &&
              trackDurationLabel(t.duration) != null)
            Padding(
              padding: const EdgeInsets.only(right: 42),
              child: Text(trackDurationLabel(t.duration)!,
                style: const TextStyle(
                  fontSize: 12, color: Color(0xFFAC9EBB))),
            )
          else
            const SizedBox(width: 40),
        ]),
      ),
    ),
  );

  void _openAlbum(SearchAlbum album) => openAlbumPage(context,
    artist:album.artist, album:album.title, artwork:album.artwork,
    collectionId:album.id, player:widget.player,
    addonService:widget.addonService, addons:widget.addons,
    library:widget.library);

  Widget _albumTile(SearchAlbum album) => GestureDetector(
    behavior:HitTestBehavior.opaque,
    onTap:()=>_openAlbum(album),
    child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,
      children:[
        AspectRatio(
          aspectRatio:1,
          child:LayoutBuilder(builder:(context,constraints) =>
            album.id == null
                ? _savedCover(album.artwork, constraints.maxWidth)
                : AppleCover(
              artist:album.artist,
              name:album.title,
              isAlbum:true,
              fallbackUrl:album.artwork,
              size:constraints.maxWidth,
              radius:10,
            ),
          ),
        ),
        const SizedBox(height:6),
        Text(album.title,maxLines:1,overflow:TextOverflow.ellipsis).semiBold(),
        Text(album.artist,maxLines:1,overflow:TextOverflow.ellipsis).small().muted(),
      ],
    ),
  );

  // Local results must not trigger a new metadata lookup for each missing image.
  Widget _savedCover(String? url, double size, {bool portrait = false}) {
    Widget placeholder() => ColoredBox(
      color: Theme.of(context).colorScheme.muted,
      child: Center(child: Icon(portrait ? LucideIcons.user : LucideIcons.music2)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(portrait ? size / 2 : 6),
      child: SizedBox.square(
        dimension: size,
        child: url != null && url.startsWith('https://')
            ? CachedNetworkImage(imageUrl: url, fit: BoxFit.cover,
                errorWidget: (_, __, ___) => placeholder())
            : placeholder(),
      ),
    );
  }

  Widget _artistTile(String artist) => SizedBox(
    width: 108,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => openArtistPage(context, artist: artist,
        account: _usingAppleCatalog ? widget.account : null,
        player: widget.player, addonService: widget.addonService,
        addons: widget.addons, library: widget.library),
      child: Column(children: [
        if (_inLibrary)
          _savedCover(widget.library.savedArtists[artist], 88, portrait: true)
        else
          ClipOval(child: ArtistArtwork(artist: artist, size: 88, radius: 44)),
        const SizedBox(height: 9),
        Text(artist, textAlign: TextAlign.center,
          maxLines: 2, overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13, fontWeight: FontWeight.w600)),
      ]),
    ),
  );

  Widget _featuredArtistCard(String artist) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => openArtistPage(context, artist: artist,
      account: _usingAppleCatalog ? widget.account : null,
      player: widget.player, addonService: widget.addonService,
      addons: widget.addons, library: widget.library),
    child: OrchidGlassPanel(
      radius: 18,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          if (_inLibrary)
            _savedCover(widget.library.savedArtists[artist], 84, portrait: true)
          else
            ClipOval(child: ArtistArtwork(artist: artist, size: 84, radius: 42)),
          const SizedBox(width: 14),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('TOP ARTIST').xSmall().muted(),
              const SizedBox(height: 5),
              Text(artist, maxLines: 2,
                overflow: TextOverflow.ellipsis).xLarge().semiBold(),
            ],
          )),
          const Icon(LucideIcons.chevronRight),
        ]),
      ),
    ),
  );

  Widget _artistShelf(List<String> artists) => SizedBox(
    height: 133,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: artists.length,
      separatorBuilder: (_, __) => const SizedBox(width: 14),
      itemBuilder: (context, index) => _artistTile(artists[index]),
    ),
  );

  Widget _playlistCover(String? url) => LayoutBuilder(
    builder:(context, constraints) => ClipRRect(
      borderRadius:BorderRadius.circular(10),
      child:SizedBox(
        width:constraints.maxWidth,
        height:constraints.maxWidth,
        child:url != null && url.startsWith('https://')
          ? CachedNetworkImage(
              imageUrl:url,
              fit:BoxFit.cover,
              errorWidget:(_,__,___)=>_emptyPlaylistCover(),
            )
          : _emptyPlaylistCover(),
      ),
    ),
  );

  Widget _emptyPlaylistCover() => const OrchidGlassPanel(
    radius:10,
    child:Center(child:Icon(LucideIcons.listMusic,size:30)),
  );

  Widget _playlistCard({
    required String title,
    required String subtitle,
    required String? image,
    required VoidCallback onTap,
  }) => GestureDetector(
    behavior:HitTestBehavior.opaque,
    onTap:onTap,
    child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,
      children:[
        AspectRatio(
          aspectRatio:1,
          child:_playlistCover(image),
        ),
        const SizedBox(height:6),
        Text(title,maxLines:1,overflow:TextOverflow.ellipsis).semiBold(),
        Text(subtitle,maxLines:1,overflow:TextOverflow.ellipsis).small().muted(),
      ],
    ),
  );

  Widget _playlistTile(MusicPlaylist p) => _playlistCard(
    title:p.name,
    subtitle:'Your playlist · ${p.songs.length} songs',
    image:p.songs.isNotEmpty ? p.songs.first.artwork : null,
    onTap:()=>_playPlaylist(p),
  );

  TrackResult _applePlaylistTrack(Map<String,dynamic> item) => TrackResult(
    id:(item['id'] ?? '').toString(),
    title:(item['title'] ?? '').toString(),
    artist:(item['artist'] ?? '').toString(),
    album:item['album']?.toString(),
    artworkUrl:item['image']?.toString(),
    duration:item['duration'] is num ? (item['duration'] as num).toInt() : null,
    previewUrl:item['previewUrl']?.toString(),
    shareUrl:item['url']?.toString(),
    sourceId:'apple-music', sourceName:'Apple Music',
  );

  void _openApplePlaylist(Map<String,dynamic> item) {
    final id = item['id']?.toString() ?? '';
    if(id.isEmpty) return;
    final future = widget.account.applePlaylist(id);
    showContentDrawer(context, musicDetail: true, paper: true, builder:(sheetContext) =>
      FutureBuilder<Map<String,dynamic>>(
        future:future,
        builder:(context,snapshot) {
          final raw = snapshot.data;
          final songs = (raw?['tracks'] is List
              ? (raw!['tracks'] as List).whereType<Map>()
                  .map((entry)=>_applePlaylistTrack(Map<String,dynamic>.from(entry)))
                  .toList()
              : <TrackResult>[]);
          final name = (raw?['name'] ?? item['name'] ?? 'Apple Music playlist').toString();
          final width = MediaQuery.sizeOf(context).width;
          final mobile = width < 600;
          final curator = (raw?['curator'] ?? item['curator'] ?? 'Apple Music').toString();
          final artwork = (raw?['image'] ?? item['image'])?.toString();
          void play({bool shuffle = false}) {
            final queue = [...songs];
            if (shuffle) queue.shuffle();
            widget.player.setAddons(widget.addons);
            widget.player.playTrack(queue.first, fromQueue: queue).catchError(
              (Object e) => debugPrint('[Orchid Apple Playlist] Playback failed: $e'));
          }
          final content = ListView(
              padding: mobile ? EdgeInsets.fromLTRB(18, 60 + MediaQuery.paddingOf(context).top,
                18, OrchidStyle.iosDockClearance(context) + 20) : const EdgeInsets.all(20),
              children:[
                if (mobile) MobileAlbumHeader(
                  cover: SizedBox.square(dimension: width * .68, child: _playlistCover(artwork)),
                  title: name, artist: curator, openArtist: null,
                  metadata: songs.isEmpty ? '' : '${songs.length} songs',
                  play: songs.isEmpty ? null : () => play(),
                  shuffle: songs.isEmpty ? null : () => play(shuffle: true),
                  enqueue: songs.isEmpty ? null : () => songs.forEach(widget.player.addToQueue),
                ) else ...[
                  const SizedBox(height:12),
                  Text(name).x2Large().semiBold(),
                  const SizedBox(height:5),
                  Text(curator).muted(),
                ],
                const SizedBox(height:14),
                if(snapshot.connectionState != ConnectionState.done)
                  const Text('Loading Apple Music tracks…').muted()
                else if(snapshot.hasError)
                  Text('Could not load playlist: ${snapshot.error}').muted()
                else if(songs.isEmpty)
                  const Text('No playable song metadata found.').muted()
                else ...[
                  if (!mobile) OrchidAdaptiveControls.button(prominent: true,
                    onPressed: () => play(), child:const Text('Play all')),
                  const SizedBox(height:12),
                  for(final song in songs)
                    _trackTile(song),
                ],
              ],
          );
          return mobile ? AlbumPaper(artwork: artwork, child: content) : Scaffold(child: content);
        },
      ),
    );
  }

  Widget _applePlaylistTile(Map<String,dynamic> item) => _playlistCard(
    title:item['name']?.toString() ?? 'Apple Music Playlist',
    subtitle:'Apple Music · ${item['curator'] ?? 'Apple Music'}',
    image:item['image']?.toString(),
    onTap:()=>_openApplePlaylist(item),
  );

  Widget _coverGrid(List<Widget> items) => LayoutBuilder(
    builder:(context,constraints) {
      final columns=(constraints.maxWidth / 145).floor().clamp(2,9).toInt();
      return GridView.builder(
        shrinkWrap:true,
        physics:const NeverScrollableScrollPhysics(),
        itemCount:items.length,
        gridDelegate:SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount:columns,
          crossAxisSpacing:10,
          mainAxisSpacing:12,
          childAspectRatio:0.78,
        ),
        itemBuilder:(context,index)=>items[index],
      );
    },
  );

  Widget _showMoreButton({
    required bool expanded,
    required VoidCallback onPressed,
  }) => Padding(
    padding:const EdgeInsets.symmetric(vertical:10),
    child:OrchidAdaptiveControls.button(
      onPressed:onPressed,
      child:Text(expanded ? 'Show Less' : 'Show More'),
    ),
  );

  Widget _section(String title,int length) => Padding(
    padding:const EdgeInsets.fromLTRB(0,20,0,8),
    child:OrchidSectionHeader(title:title,subtitle:'$length results'),
  );

  bool get _mobileSearch => MediaQuery.sizeOf(context).width < 850;

  String _categoryLabel(SearchCategory category) => switch (category) {
    SearchCategory.all => 'All',
    SearchCategory.tracks => 'Tracks',
    SearchCategory.albums => 'Albums',
    SearchCategory.artists => 'Artists',
    SearchCategory.playlists => 'Playlists',
  };

  IconData _categoryIcon(SearchCategory category) => switch (category) {
    SearchCategory.all => LucideIcons.layoutGrid,
    SearchCategory.tracks => LucideIcons.music2,
    SearchCategory.albums => LucideIcons.library,
    SearchCategory.artists => LucideIcons.user,
    SearchCategory.playlists => LucideIcons.listMusic,
  };

  Widget _scopePicker() => Padding(
    padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
    child: Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: _mobileSearch ? double.infinity : 320,
        child: CupertinoSlidingSegmentedControl<bool>(
          groupValue: _inLibrary,
          backgroundColor: Theme.of(context).colorScheme.muted,
          thumbColor: Theme.of(context).colorScheme.background,
          children: {
            for (final local in [false, true])
              local: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(local ? 'Your Library' : 'Catalog',
                  style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.foreground,
                    fontWeight: local == _inLibrary ? FontWeight.w600 : FontWeight.w400,
                  )),
              ),
          },
          onValueChanged: (local) {
            if (local == null || local == _inLibrary) return;
            _inLibrary = local;
            unawaited(_search());
          },
        ),
      ),
    ),
  );

  Widget _mobileSearchBar() => Padding(
    padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
    child: Row(children: [
      Expanded(child: Container(
        height: 46,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.muted,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 17),
          child: Row(children: [
            Icon(LucideIcons.search, size: 20,
              color: Theme.of(context).colorScheme.mutedForeground),
            const SizedBox(width: 12),
            Expanded(child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _controller,
              builder: (context, value, _) => Stack(
                alignment: Alignment.centerLeft,
                children: [
                  if (value.text.isEmpty)
                    IgnorePointer(child: Text('Artists, Songs, Albums, and More',
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.mutedForeground))),
                  EditableText(
                    controller: _controller,
                    focusNode: _searchFocus,
                    style: TextStyle(fontSize: 16,
                      color: Theme.of(context).colorScheme.foreground, height: 1.25),
                    cursorColor: OrchidStyle.libraryAccent,
                    backgroundCursorColor: OrchidStyle.libraryAccent,
                    selectionColor: const Color(0x33FF2D55),
                    maxLines: 1,
                    keyboardType: TextInputType.text,
                    // Filter chips share this search surface. Do not let
                    // pointer taps outside EditableText steal its focus.
                    onTapOutside: (_) {},
                    onChanged: _onQueryChanged,
                    onSubmitted: (_) => _submitSearch(),
                  ),
                ],
              ),
            )),
          ]),
        ),
      )),
      if (_searchFocus.hasFocus || _controller.text.isNotEmpty) ...[
        const SizedBox(width: 11),
        GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_controller.text.isNotEmpty) {
            _controller.clear();
            _onQueryChanged('');
          } else {
            _searchFocus.unfocus();
          }
        },
        child: Container(
          width: 44, height: 44,
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.muted, shape: BoxShape.circle),
          child: Icon(LucideIcons.x, size: 21, color: Theme.of(context).colorScheme.foreground),
        ),
      ),
      ],
    ]),
  );

  Widget _mobileCategoryChips() => SizedBox(
    height: 43,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      children: [
        for (final category in SearchCategory.values)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _choose(category),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: category == _category
                    ? OrchidStyle.libraryAccent : Theme.of(context).colorScheme.muted,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(_categoryIcon(category), size: 13,
                    color: category == _category
                      ? OrchidStyle.libraryPaper : Theme.of(context).colorScheme.mutedForeground),
                  const SizedBox(width: 5),
                  Text(_categoryLabel(category),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: category == _category
                        ? FontWeight.w600 : FontWeight.w500,
                      color: category == _category
                        ? OrchidStyle.libraryPaper : Theme.of(context).colorScheme.foreground,
                    )),
                ]),
              ),
            ),
          ),
      ],
    ),
  );

  Future<void> _removeRecentSearch(String term) =>
      _saveHistory(_recentSearches.where((entry) => entry != term).toList());

  Widget _mobileRecentSearches() {
    final count = _searchFocus.hasFocus ? _recentSearches.length : _recentSearches.length.clamp(0, 3);
    return Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Expanded(child: Text('Recent Searches',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
        GestureDetector(
          onTap: _clearSearches,
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Clear', style: TextStyle(
              fontSize: 15, color: OrchidStyle.libraryAccent,
            )),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.muted,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(children: [
          for (var i = 0; i < count; i++) ...[
            Row(children: [
              Expanded(child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _selectRecent(_recentSearches[i]),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
                  child: Row(children: [
                    Container(
                      height: 36, width: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Theme.of(context).colorScheme.background,
                      ),
                      child: Icon(LucideIcons.history,
                        size: 17, color: Theme.of(context).colorScheme.mutedForeground),
                    ),
                    const SizedBox(width: 13),
                    Expanded(child: Text(_recentSearches[i],
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15,
                        color: Theme.of(context).colorScheme.foreground))),
                  ]),
                ),
              )),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _removeRecentSearch(_recentSearches[i]),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 18, 18, 18),
                  child: Icon(LucideIcons.x, size: 17,
                    color: Theme.of(context).colorScheme.mutedForeground),
                ),
              ),
            ]),
            if (i < count - 1)
              SizedBox(height: .5,
                child: ColoredBox(color: Theme.of(context).colorScheme.border)),
          ],
        ]),
      ),
    ]),
  );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.library, widget.addonService.downloads]),
      builder:(context,_) => ListView(
        padding:EdgeInsets.only(top:MediaQuery.paddingOf(context).top,
          bottom:OrchidStyle.iosDockClearance(context) + (MediaQuery.sizeOf(context).width >= 850 ? 110 : 0)),
        children:[
      if (_mobileSearch) ...[
        const Padding(padding: EdgeInsets.fromLTRB(20, 20, 20, 5),
          child: Text('Search', style: OrchidStyle.heading)),
        _mobileSearchBar(),
        _scopePicker(),
        if (_searchFocus.hasFocus || _controller.text.trim().isNotEmpty)
          _mobileCategoryChips(),
        if (_controller.text.trim().isEmpty) ...[
          if (_recentSearches.isNotEmpty) _mobileRecentSearches(),
          if (!_inLibrary) Padding(padding: const EdgeInsets.fromLTRB(20, 15, 20, 12),
            child: Column(children: [
              const OrchidSectionHeader(title: 'Browse Categories'),
              MusicCategoryGrid(labels: MusicCategoryGrid.genres, onSelect: _selectRecent),
            ])),
        ],
      ] else ...[
        widget.header,
        const Padding(
          padding:EdgeInsets.fromLTRB(20,20,20,14),
          child:OrchidHero(
            eyebrow:'Explore',title:'Find your next favorite.',
            description:'Search tracks, albums, artists and your playlists.',
            icon:LucideIcons.search,
          ),
        ),
        Padding(
          padding:const EdgeInsets.fromLTRB(20,8,20,10),
          child:Row(children:[
            Expanded(
              child: OrchidGlassPanel(
                radius: 14,
                transparentOnDesktop: false,
                child: SizedBox(
                  height: 46,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(children: [
                      const Icon(LucideIcons.search,
                        size: 18, color: Color(0xFFCDBAE2)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _controller,
                          builder: (context, value, _) => Stack(
                            alignment: Alignment.centerLeft,
                            children: [
                              if (value.text.isEmpty)
                                const IgnorePointer(
                                  child: Text('Search songs, artists, albums…',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Color(0xFFB8A9C6),
                                    )),
                                ),
                              EditableText(
                                controller: _controller,
                                focusNode: _searchFocus,
                                style: const TextStyle(
                                  color: Color(0xFFF7F0FF),
                                  fontSize: 14,
                                  height: 1.25,
                                ),
                                cursorColor: OrchidStyle.lilac,
                                backgroundCursorColor: OrchidStyle.lilac,
                                selectionColor: const Color(0x665F4391),
                                maxLines: 1,
                                keyboardType: TextInputType.text,
                                onChanged: _onQueryChanged,
                                onSubmitted: (_) => _submitSearch(),
                              ),
                            ],
                          ),
                        ),
                      ),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _controller,
                        builder: (context, value, _) => value.text.isEmpty
                          ? const SizedBox.shrink()
                          : GestureDetector(
                              onTap: () {
                                _controller.clear();
                                _onQueryChanged('');
                                _searchFocus.requestFocus();
                              },
                              child: const Padding(
                                padding: EdgeInsets.all(6),
                                child: Icon(LucideIcons.x,
                                  size: 16, color: Color(0xFFBEACC9)),
                              ),
                            ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
            const SizedBox(width:8),
            OrchidAdaptiveControls.button(prominent: true, onPressed:_searching?null:_submitSearch,
              child:_searching ? const OrchidLoadingIndicator() : const Text('Search')),
          ]),
        ),
        _scopePicker(),
        if (_searchFocus.hasFocus || _controller.text.trim().isNotEmpty)
          SizedBox(height:58,child:ListView(
          scrollDirection:Axis.horizontal,
          padding:const EdgeInsets.symmetric(horizontal:18,vertical:7),
          children:[
            for(final category in SearchCategory.values)
              Padding(padding:const EdgeInsets.only(right:8),
                child:category==_category
                  ? OrchidAdaptiveControls.button(prominent: true, 
                      onPressed:()=>_choose(category),
                      child:Text(category.name == 'all'?'All':
                        '${category.name[0].toUpperCase()}${category.name.substring(1)}'))
                  : OrchidAdaptiveControls.button(
                      onPressed:()=>_choose(category),
                      child:Text(category.name == 'all'?'All':
                        '${category.name[0].toUpperCase()}${category.name.substring(1)}')),
              ),
          ],
        )),
        if (_controller.text.trim().isEmpty && _recentSearches.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Expanded(child: Text('Recently searched',
                    style: TextStyle(fontSize: 16,
                      fontWeight: FontWeight.w600))),
                  OrchidAdaptiveControls.button(
                    onPressed: _clearSearches,
                    child: const Text('Clear'),
                  ),
                ]),
                const SizedBox(height: 10),
                for (final term in _recentSearches)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _selectRecent(term),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(children: [
                        const Icon(LucideIcons.history, size: 17,
                          color: Color(0xFFB8A9C6)),
                        const SizedBox(width: 13),
                        Expanded(child: Text(term,
                          maxLines: 1, overflow: TextOverflow.ellipsis)),
                        Semantics(
                          button: true,
                          label: 'Remove $term from recent searches',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _removeRecentSearch(term),
                            child: const Padding(
                              padding: EdgeInsets.all(10),
                              child: Icon(LucideIcons.x, size: 16),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
      ],
      ..._results(),
     ],
    ),
   );
  }

  List<Widget> _results() {
    final query = _controller.text.trim();
    if (query.isEmpty) {
      if (!_inLibrary || _recentSearches.isNotEmpty) return const [];
      return [
        Padding(
          padding: const EdgeInsets.all(20),
          child: const Text('Search saved music, playlists, and downloads.').muted(),
        ),
      ];
    }
    final local = _inLibrary
        ? LibrarySearch(widget.library, query, downloads: widget.addonService.downloads.songs)
        : null;
    final tracks = local?.tracks ?? _tracks;
    final albums = local?.albums ?? _albums.map((album) => (
      id: album.id, title: album.title, artist: album.artist, artwork: album.artwork,
    )).toList();
    final artists = local?.artists ?? _artists;
    final playlists = local?.playlists ?? _playlists;
    final count = (_tracksOn ? tracks.length : 0) +
        (_albumsOn ? albums.length : 0) +
        (_artistsOn ? artists.length : 0) +
        (_playlistsOn ? playlists.length : 0);
    final status = _inLibrary
        ? (count == 0 ? 'No matches in your library' : '$count ${count == 1 ? "result" : "results"}')
        : _status;
    return [
      if(status!=null)
        Padding(padding:const EdgeInsets.symmetric(horizontal:20,vertical:6),
          child:Align(alignment:Alignment.centerLeft,
            child:Text(status).small().muted())),
      Padding(
        padding:const EdgeInsets.fromLTRB(16,4,16,20),
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            if(_artistsOn && artists.isNotEmpty)...[
              _section((_category == SearchCategory.artists || artists.length > 1)
                  ? 'Artists' : 'Artist', artists.length),
              if (_category == SearchCategory.artists || artists.length > 1)
                _artistShelf(artists)
              else
                _featuredArtistCard(artists.first),
            ],
            if(_tracksOn && tracks.isNotEmpty)...[
              _section('Tracks',tracks.length),
              ...(_showAllTracks ? tracks : tracks.take(15)).map(_trackTile),
              if(tracks.length > 15)
                _showMoreButton(
                  expanded:_showAllTracks,
                  onPressed:()=>setState(() => _showAllTracks = !_showAllTracks),
                ),
            ],
            if(_albumsOn && albums.isNotEmpty)...[
              _section('Albums',albums.length),
              _coverGrid(
                (_showAllAlbums ? albums : albums.take(15))
                    .map(_albumTile).toList(),
              ),
              if(albums.length > 15)
                _showMoreButton(
                  expanded:_showAllAlbums,
                  onPressed:()=>setState(() => _showAllAlbums = !_showAllAlbums),
                ),
            ],
            if(_playlistsOn && (playlists.isNotEmpty || _applePlaylists.isNotEmpty))...[
              _section('Playlists',playlists.length + _applePlaylists.length),
              _coverGrid([
                ...playlists.map(_playlistTile),
                ..._applePlaylists.map(_applePlaylistTile),
              ].take(_showAllPlaylists ? playlists.length + _applePlaylists.length : 15).toList()),
              if(playlists.length + _applePlaylists.length > 15)
                _showMoreButton(
                  expanded:_showAllPlaylists,
                  onPressed:()=>setState(() => _showAllPlaylists = !_showAllPlaylists),
                ),
            ],

           ],
         ),
       ),
    ];
  }
}
