import 'dart:async';
import 'package:flutter/cupertino.dart' as ios;
import '../widgets/browse_spotlight.dart' show sleeveFallback;
import '../widgets/orchid_detail_header.dart';
import '../widgets/segments.dart';
import '../widgets/shell_scope.dart';
import 'package:flutter/services.dart' show TextInputAction;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import '../widgets/orchid_adaptive_controls.dart';

import '../models/addon.dart';
import '../services/addon_service.dart';
import '../services/music_catalog_service.dart';
import '../services/orchid_account.dart';
import '../services/playback_failure.dart';
import '../widgets/apple_cover.dart';
import '../widgets/download_status.dart';
import '../widgets/content_drawer.dart';
import '../services/library_search.dart';
import '../services/music_library.dart';
import '../services/player_service.dart';
import '../widgets/artist_artwork.dart';
import '../widgets/orchid_style.dart';
import '../widgets/music_category_grid.dart';
import '../widgets/mobile_catalog_header.dart';
import '../widgets/playback_source.dart';
import '../widgets/playlist_artwork.dart';
import '../widgets/search_source_picker.dart';
import '../widgets/song_context_menu.dart';
import '../widgets/track_duration.dart';
import '../widgets/youtube_results.dart';
import 'music_detail_pages.dart';
import 'youtube_screen.dart';

enum SearchCategory { all, artists, tracks, youtube, albums, playlists }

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
  static const _sourceKey = 'orchid_search_source_v1';
  String _savedSource = SearchSource.all;
  String get _source => SearchSource.current(_savedSource, widget.addons);
  InstalledAddon? get _onlyAddon => widget.addons
      .where((addon) => addon.baseUrl == _source).firstOrNull;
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
        _savedSource = preferences.getString(_sourceKey) ?? _savedSource;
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
  bool get _youTubeOn => _category == SearchCategory.youtube;
  bool _youTubeMusic = true;
  List<TrackResult> _videos = [];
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
    } else if (_youTubeOn) {
      // The server's few daily searches are not spent on half-typed words.
      setState(() {
        _videos = [];
        _searching = false;
        _status = 'Press Search to look on YouTube';
      });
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
        _videos=[]; _searching=false; _status=null; });
      return;
    }
    if (_youTubeOn) return _searchYouTube(query, generation);
    final songsElsewhere = _tracksOn && _onlyAddon != null;
    if (songsElsewhere && _category == SearchCategory.tracks) {
      // Nothing here comes from Apple Music.
      setState(() { _tracks=[]; _albums=[]; _artists=[]; _applePlaylists=[];
        _searching=true; _status='Searching…'; });
      return _finishTrackSearch(query, generation, []);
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
        _tracks=_tracksOn && !songsElsewhere?tracks:[];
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
            _tracksOn && !songsElsewhere?catalog.searchTracks(query):Future.value(<TrackResult>[]),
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

  Future<void> _searchYouTube(String query, int generation) async {
    setState(() { _videos = []; _searching = true; _status = 'Searching…'; });
    String? status;
    var videos = <TrackResult>[];
    try {
      if (!widget.account.signedIn) {
        status = 'Sign in to search YouTube';
      } else {
        videos = YouTubeResults.parse(await widget.account
            .searchYouTube(query, music: _youTubeMusic));
        if (videos.isEmpty) status = 'Nothing found on YouTube';
      }
    } catch (error) {
      debugPrint('[Orchid Search] YouTube search failed: $error');
      // Older servers have no such page and answer without JSON.
      status = '$error'.contains('HTTP 404')
          ? 'YouTube search is not set up on this server'
          : error is OrchidAuthException
              ? error.message
              : 'YouTube search is unavailable. Try again.';
    }
    if (!mounted || generation != _generation) return;
    setState(() { _videos = videos; _searching = false; _status = status; });
  }

  void _setYouTubeMusic(bool music) {
    if (music == _youTubeMusic) return;
    setState(() => _youTubeMusic = music);
    unawaited(_search());
  }

  List<Widget> _youTubeResults() => [
    Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
      child: Align(alignment: Alignment.centerLeft, child: OrchidSegments(
        labels: const ['Songs', 'Videos'],
        selected: _youTubeMusic ? 'Songs' : 'Videos',
        onSelect: (label) => _setYouTubeMusic(label == 'Songs'))),
    ),
    if (_status != null)
      Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: Text(_status!).small().muted()),
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      child: Column(children: [
        for (final video in _videos)
          SongContextMenu(
            key: ValueKey(video.id),
            track: video,
            player: widget.player,
            library: widget.library,
            addonService: widget.addonService,
            addons: widget.addons,
            child: YouTubeVideoTile(video,
              onTap: () => openYouTube(context, widget.player, video)),
          ),
      ]),
    ),
  ];

  String? _resultStatus({bool searching = false}) {
    final count = _tracks.length + _albums.length + _artists.length +
        (_playlistsOn ? _playlists.length + _applePlaylists.length : 0);
    if (count == 0) return searching ? 'Checking other sources…' : 'No results found';
    return null;
  }

  Future<void> _finishTrackSearch(String query, int generation,
      List<TrackResult> catalog, {bool catalogFailed = false}) async {
    List<TrackResult> tracks = catalog;
    final rateLimited = <String>{};
    final only = _onlyAddon;
    String? failed;
    try {
      tracks = only != null
          ? await widget.addonService.searchOneAddon(only, query)
          : await widget.addonService.searchCatalogSongs(query,
              _source == SearchSource.apple ? const [] : widget.addons, catalog,
              onRateLimited: rateLimited.add);
    } catch (error) {
      if (only != null) {
        tracks = [];
        if (error is AddonRequestFailure && error.status == 429) {
          rateLimited.add(only.manifest.name);
        } else {
          failed = '${only.manifest.name} could not search. Try another source.';
        }
      }
      debugPrint('[Orchid Search] Additional sources unavailable (${error.runtimeType})');
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _tracks = tracks;
      _searching = false;
      final results = failed ?? (catalogFailed && tracks.isEmpty && only == null
          ? 'Music search is temporarily unavailable. Try again.'
          : _resultStatus());
      _status = rateLimited.isEmpty ? results
          : [if (results != null) results, "${rateLimited.join(', ')} temporarily rate limited"].join(' · ');
    });
  }

  Future<void> _setSource(String source) async {
    setState(() => _savedSource = source);
    unawaited(_search());
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_sourceKey, source);
    } catch (error) {
      debugPrint('[Orchid Search] Could not remember the source: $error');
    }
  }

  void _choose(SearchCategory category) {
    // Selecting a search filter must not dismiss the text field or keyboard.
    if (!_searchFocus.hasFocus) _searchFocus.requestFocus();
    if (_category == category) return;
    setState(() => _category = category);
    _search();
  }

  void _play(TrackResult track, {List<TrackResult>? queue}) {
    widget.player.setAddons(widget.addons);
    widget.player.playTrack(track, fromQueue: queue).catchError((Object e) {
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
  Widget _trackTile(TrackResult t,
      {List<TrackResult>? queue, bool showSource = true}) => SongContextMenu(
    track: t,
    player: widget.player,
    library: widget.library,
    addonService: widget.addonService,
    addons: widget.addons,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _play(t, queue: queue),
      child: Container(
        decoration: BoxDecoration(border: Border(bottom:
          BorderSide(width: .5, color: Theme.of(context).colorScheme.border))),
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          DownloadCover.track(widget.addonService.downloads, t,
            size: 48, radius: 6,
            fallback: t.sourceId == 'orchid-library'
                ? _savedCover(t.artworkUrl, 48,
                    sleeve: sleeveFallback(t.artist, t.title, t.album))
                : AppleCover(
            artist: t.artist,
            name: t.title,
            album: t.album,
            fallbackUrl: t.artworkUrl,
            placeholder: sleeveFallback(t.artist, t.title, t.album),
            preferredUrl: t.sourceId == 'apple-music' ? t.artworkUrl : null,
            size: 48,
            radius: 6,
          )),
          const SizedBox(width: 14),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: _mobileSearch ? 17 : 15.5)),
              const SizedBox(height: 2),
              Row(children: [
                Flexible(child: Text(t.artist,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.mutedForeground))),
                if (showSource && t.sourceLabel.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  SourceIcon(t.sourceLabel),
                ],
              ]),
            ],
          )),
          // Wide windows give the album its own column.
          if (!_mobileSearch && t.album?.trim().isNotEmpty == true)
            Expanded(child: Text(t.album!, maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14, color: Theme.of(context).colorScheme.mutedForeground))),
          DownloadStatus.track(widget.addonService.downloads, t),
          // SongContextMenu supplies the visible ellipsis on mobile.
          if (MediaQuery.sizeOf(context).width >= 850 &&
              trackDurationLabel(t.duration) != null)
            Padding(
              padding: const EdgeInsets.only(right: 42),
              child: Text(trackDurationLabel(t.duration)!,
                style: TextStyle(
                  fontSize: 13, color: Theme.of(context).colorScheme.mutedForeground)),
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
                ? _savedCover(album.artwork, constraints.maxWidth,
                    sleeve: sleeveFallback(album.artist, album.title))
                : AppleCover(
              artist:album.artist,
              name:album.title,
              isAlbum:true,
              placeholder: sleeveFallback(album.artist, album.title),
              fallbackUrl:album.artwork,
              size:constraints.maxWidth,
              radius:10,
            ),
          ),
        ),
        const SizedBox(height:6),
        Text(album.title,maxLines:1,overflow:TextOverflow.ellipsis,
          style:const TextStyle(fontSize:15)),
        Text(album.artist,maxLines:1,overflow:TextOverflow.ellipsis,
          style:TextStyle(fontSize:14,color:Theme.of(context).colorScheme.mutedForeground)),
      ],
    ),
  );

  // Local results must not trigger a new metadata lookup for each missing image.
  Widget _savedCover(String? url, double size, {bool portrait = false, Widget? sleeve}) {
    Widget placeholder() => sleeve ?? ColoredBox(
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
    child: Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          if (_inLibrary)
            _savedCover(widget.library.savedArtists[artist], 56, portrait: true)
          else
            ClipOval(child: ArtistArtwork(artist: artist, size: 56, radius: 28)),
          const SizedBox(width: 14),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: _mobileSearch ? 17 : 15.5)),
              const SizedBox(height: 2),
              Text('Artist', style: TextStyle(fontSize: 14,
                color: Theme.of(context).colorScheme.mutedForeground)),
            ],
          )),
          Icon(ios.CupertinoIcons.chevron_forward, size: 16,
            color: Theme.of(context).colorScheme.mutedForeground),
        ]),
      ),
      Container(height: .5, color: Theme.of(context).colorScheme.border),
    ]),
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

  Widget _emptyPlaylistCover() => const PlaylistArtwork([]);

  Widget _playlistCard({
    required String title,
    required String subtitle,
    required String? image,
    SavedSong? coverSong,
    required VoidCallback onTap,
  }) => GestureDetector(
    behavior:HitTestBehavior.opaque,
    onTap:onTap,
    child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,
      children:[
        AspectRatio(
          aspectRatio:1,
          child: coverSong == null ? _playlistCover(image)
            : LayoutBuilder(builder: (context, box) => DownloadCover(
                widget.addonService.downloads, coverSong,
                fallback: _playlistCover(image), size: box.maxWidth, radius: 10)),

        ),
        const SizedBox(height:6),
        Text(title,maxLines:1,overflow:TextOverflow.ellipsis,
          style:const TextStyle(fontSize:15)),
        Text(subtitle,maxLines:1,overflow:TextOverflow.ellipsis,
          style:TextStyle(fontSize:14,color:Theme.of(context).colorScheme.mutedForeground)),
      ],
    ),
  );

  Widget _playlistTile(MusicPlaylist p) => _playlistCard(
    title:p.name,
    subtitle:'${p.songs.length} ${p.songs.length == 1 ? 'song' : 'songs'}',
    image: p.songs.firstOrNull?.artwork,
    coverSong: p.songs.firstOrNull,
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
    showContentDrawer(context, musicDetail: true, paper: true, immersive: true, builder:(sheetContext) =>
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
                18, OrchidStyle.iosDockClearance(context) + 20) : EdgeInsets.fromLTRB(28, 60, 28, OrchidStyle.playerClearance(context) + 28),
              children:[
                if (mobile) MobileAlbumHeader(
                  cover: SizedBox.square(dimension: width * .68, child: _playlistCover(artwork)),
                  title: name, artist: curator, openArtist: null,
                  metadata: songs.isEmpty ? '' : '${songs.length} songs',
                  play: songs.isEmpty ? null : () => play(),
                  shuffle: songs.isEmpty ? null : () => play(shuffle: true),
                  enqueue: songs.isEmpty ? null : () => songs.forEach(widget.player.addToQueue),
                ) else OrchidDetailHeader(
                  title: name, subtitle: curator, accentSubtitle: true,
                  eyebrow: songs.isEmpty ? '' : '${songs.length} songs',
                  artwork: _playlistCover(artwork),
                  actions: Row(children: [
                    CatalogGlassAction(ios.CupertinoIcons.shuffle, 'Shuffle playlist',
                      songs.isEmpty ? null : () => play(shuffle: true), size: 40),
                    const SizedBox(width: 10),
                    CatalogPlayButton(play: songs.isEmpty ? null : () => play()),
                    const SizedBox(width: 10),
                    CatalogGlassAction(LucideIcons.listPlus, 'Add playlist to queue',
                      songs.isEmpty ? null : () => songs.forEach(widget.player.addToQueue), size: 40),
                  ]),
                ),
                const SizedBox(height:14),
                if(snapshot.connectionState != ConnectionState.done)
                  const Text('Loading Apple Music tracks…').muted()
                else if(snapshot.hasError)
                  const Text('Couldn’t load this playlist. Check your connection and try again.').muted()
                else if(songs.isEmpty)
                  const Text('No playable song metadata found.').muted()
                else ...[
                  const SizedBox(height:12),
                  for(final song in songs)
                    _trackTile(song, queue: songs, showSource: false),
                ],
              ],
          );
          return AlbumPaper(artwork: artwork, child: content);
        },
      ),
    );
  }

  Widget _applePlaylistTile(Map<String,dynamic> item) => _playlistCard(
    title:item['name']?.toString() ?? 'Apple Music Playlist',
    subtitle:item['curator']?.toString().trim().isNotEmpty == true
        ? item['curator'].toString() : 'Apple Music',
    image:item['image']?.toString(),
    onTap:()=>_openApplePlaylist(item),
  );

  Widget _coverGrid(List<Widget> items) => LayoutBuilder(
    builder:(context,constraints) {
      final columns=(constraints.maxWidth / 145).floor().clamp(2,9).toInt();
      return GridView.builder(
        shrinkWrap:true,
        padding:EdgeInsets.zero,
        physics:const NeverScrollableScrollPhysics(),
        itemCount:items.length,
        gridDelegate:SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount:columns,
          crossAxisSpacing:10,
          mainAxisSpacing:12,
          mainAxisExtent: (constraints.maxWidth - (columns - 1) * 10) / columns + 62,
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

  /// Under Top Results the title opens that kind on its own.
  Widget _section(String title, SearchCategory category) => Padding(
    padding:const EdgeInsets.fromLTRB(0,18,0,2),
    child: OrchidSectionHeader(title: title,
      onOpen: _category == category ? null : () => _choose(category)),
  );

  bool get _mobileSearch => MediaQuery.sizeOf(context).width < 850;

  String _categoryLabel(SearchCategory category) => switch (category) {
    SearchCategory.all => 'Top Results',
    SearchCategory.tracks => 'Songs',
    SearchCategory.albums => 'Albums',
    SearchCategory.artists => 'Artists',
    SearchCategory.playlists => 'Playlists',
    SearchCategory.youtube => 'YouTube',
  };

  void _setScope(bool? local) {
    if (local == null || local == _inLibrary) return;
    _inLibrary = local;
    if (local && _youTubeOn) _category = SearchCategory.all;
    unawaited(_search());
  }

  static const _scopes = ['Catalog', 'Your Library'];

  Widget _scopePicker() => OrchidSegments(labels: _scopes,
    selected: _scopes[_inLibrary ? 1 : 0], expand: _mobileSearch,
    onSelect: (label) => _setScope(label == _scopes[1]));

  // Phones ask where to search once a search has begun.
  bool get _scopeVisible => !_mobileSearch || _inLibrary ||
      _searchFocus.hasFocus || _controller.text.trim().isNotEmpty;

  String get _placeholder => _inLibrary ? 'Artists, Songs, and More in Your Library'
      : 'Artists, Songs, Lyrics & More';

  Widget _iosSearchBar() {
    final scheme = Theme.of(context).colorScheme;
    return Row(children: [
      Expanded(child: ios.CupertinoSearchTextField(
        controller: _controller,
        focusNode: _searchFocus,
        autocorrect: false,
        cursorColor: scheme.primary,
        itemColor: scheme.mutedForeground,
        backgroundColor: scheme.foreground.withValues(alpha:
          scheme.brightness == Brightness.light ? .075 : .14),
        borderRadius: BorderRadius.circular(22),
        prefixInsets: const EdgeInsetsDirectional.only(start: 12),
        suffixInsets: const EdgeInsetsDirectional.only(end: 10),
        padding: const EdgeInsetsDirectional.fromSTEB(7, 11, 6, 11),
        placeholder: _placeholder,
        placeholderStyle: TextStyle(fontSize: 17, color: scheme.mutedForeground),
        style: DefaultTextStyle.of(context).style.copyWith(
          fontSize: 17, color: scheme.foreground),
        onChanged: _onQueryChanged,
        onSubmitted: (_) => _submitSearch(),
      )),
      if (_searchFocus.hasFocus)
        ios.CupertinoButton(
          padding: const EdgeInsetsDirectional.only(start: 12),
          onPressed: () {
            _controller.clear();
            _onQueryChanged('');
            _searchFocus.unfocus();
          },
          child: Text('Cancel', style: TextStyle(color: scheme.primary)),
        ),
    ]);
  }

  Widget _plainSearchBar() {
    final scheme = Theme.of(context).colorScheme;
    final focused = _searchFocus.hasFocus;
    return Row(children: [
      Expanded(child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: _mobileSearch ? 44 : 36,
        decoration: BoxDecoration(
          color: _mobileSearch || !focused
              ? scheme.foreground.withValues(alpha: .07) : scheme.background,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(width: 3, color: !_mobileSearch && focused
              ? scheme.primary.withValues(alpha: .6) : const Color(0x00000000)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(children: [
          Icon(ios.CupertinoIcons.search, size: 17, color: scheme.mutedForeground),
          const SizedBox(width: 8),
          Expanded(child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) => Stack(
              alignment: Alignment.centerLeft,
              children: [
                if (value.text.isEmpty)
                  IgnorePointer(child: Text(_placeholder,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15.5, color: scheme.mutedForeground))),
                EditableText(
                  controller: _controller,
                  focusNode: _searchFocus,
                  style: DefaultTextStyle.of(context).style.copyWith(
                    fontSize: 15.5, color: scheme.foreground, height: 1.25),
                  cursorColor: scheme.primary,
                  backgroundCursorColor: OrchidStyle.libraryAccent,
                  selectionColor: scheme.primary.withValues(alpha: .22),
                  textInputAction: TextInputAction.search,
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
          if (_searching) const Padding(padding: EdgeInsets.only(left: 6),
            child: OrchidLoadingIndicator()),
          if (_controller.text.isNotEmpty) Semantics(
            button: true, label: 'Clear search',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _clearQuery,
              child: Padding(padding: const EdgeInsets.only(left: 8),
                child: Icon(ios.CupertinoIcons.xmark_circle_fill, size: 17,
                  color: scheme.mutedForeground)))),
        ]),
      )),
      if (_mobileSearch && focused) GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () { _clearQuery(); _searchFocus.unfocus(); },
        child: Padding(padding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
          child: Text('Cancel', style: TextStyle(fontSize: 17, color: scheme.primary)))),
    ]);
  }

  void _clearQuery() {
    _controller.clear();
    _onQueryChanged('');
  }

  /// Phones put a large title above the field. Wide windows centre the field
  /// in the toolbar and keep the scope at the trailing edge.
  Widget _searchHeader() => _mobileSearch
      ? Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
          child: Column(children: [
            if (!_searchFocus.hasFocus) ...[
              const RootHeader('Search'),
              const SizedBox(height: 8),
            ],
            OrchidStyle.isIOS ? _iosSearchBar() : _plainSearchBar(),
            if (_scopeVisible) ...[const SizedBox(height: 10), _scopePicker()],
          ]))
      : Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
          child: Row(children: [
            const Spacer(flex: 2),
            SizedBox(width: MediaQuery.sizeOf(context).width >= 1100 ? 380 : 290,
              child: _plainSearchBar()),
            Expanded(flex: 2, child: Align(alignment: Alignment.centerRight,
              child: _scopePicker())),
          ]));

  Widget _categoryChips() => SizedBox(
    height: 48,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      children: [
        if (!_inLibrary && !_youTubeOn &&
            SearchSource.searchable(widget.addons).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: SearchSourceChip(source: _source, addons: widget.addons,
              onChanged: _setSource),
          ),
        for (final category in SearchCategory.values.where((c) =>
            !_inLibrary || c != SearchCategory.youtube))
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _choose(category),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: category == _category
                    ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.muted,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(_categoryLabel(category),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: category == _category
                        ? FontWeight.w600 : FontWeight.w500,
                      color: category == _category
                        ? Theme.of(context).colorScheme.primaryForeground : Theme.of(context).colorScheme.foreground,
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

  Widget _desktopRecentSearches() => Padding(
    padding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      OrchidSectionHeader(title: 'Recent Searches',
        trailing: GhostButton(onPressed: _clearSearches, child: Text('Clear',
          style: TextStyle(color: Theme.of(context).colorScheme.primary)))),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final term in _recentSearches)
          DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.muted,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              GhostButton(onPressed: () => _selectRecent(term),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(LucideIcons.history, size: 16,
                    color: Theme.of(context).colorScheme.mutedForeground),
                  const SizedBox(width: 8),
                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200),
                    child: Text(term, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ])),
              IconButton.ghost(onPressed: () => _removeRecentSearch(term),
                icon: Icon(LucideIcons.x, size: 15,
                  color: Theme.of(context).colorScheme.mutedForeground,
                  semanticLabel: 'Remove $term from recent searches')),
            ]),
          ),
      ]),
    ]),
  );

  Widget _mobileRecentSearches() {
    final count = _searchFocus.hasFocus ? _recentSearches.length : _recentSearches.length.clamp(0, 3);
    return Padding(
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Expanded(child: Text('Recent Searches',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
        ios.CupertinoButton(
          onPressed: _clearSearches,
          padding: EdgeInsets.zero,
          child: Text('Clear', style: TextStyle(
            fontSize: 16, color: Theme.of(context).colorScheme.primary,
          )),
        ),
      ]),
      const SizedBox(height: 4),
      Column(children: [
          for (var i = 0; i < count; i++) ...[
            Row(children: [
              Expanded(child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _selectRecent(_recentSearches[i]),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 9, 4, 9),
                  child: Row(children: [
                    Container(
                      height: 36, width: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Theme.of(context).colorScheme.muted,
                      ),
                      child: Icon(ios.CupertinoIcons.clock,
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
              ios.CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                onPressed: () => _removeRecentSearch(_recentSearches[i]),
                child: Icon(OrchidStyle.isIOS ? ios.CupertinoIcons.xmark_circle_fill : LucideIcons.x,
                  size: 18, color: Theme.of(context).colorScheme.mutedForeground,
                  semanticLabel: 'Remove ${_recentSearches[i]} from recent searches'),
              ),
            ]),
            if (i < count - 1)
              Padding(padding: const EdgeInsets.only(left: 49),
                child: SizedBox(height: .5,
                  child: ColoredBox(color: Theme.of(context).colorScheme.border))),
          ],
        ]),
    ]),
  );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.library, widget.addonService.downloads]),
      builder:(context,_) => ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding:EdgeInsets.only(top:MediaQuery.paddingOf(context).top,
          bottom:OrchidStyle.iosDockClearance(context) + (MediaQuery.sizeOf(context).width >= 850 ? 110 : 0)),
        children:[
      widget.header,
      _searchHeader(),
      if (_searchFocus.hasFocus || _controller.text.trim().isNotEmpty)
        _categoryChips(),
      if (_controller.text.trim().isEmpty) ...[
        if (_recentSearches.isNotEmpty)
          if (_mobileSearch) _mobileRecentSearches() else _desktopRecentSearches(),
        if (!_inLibrary) Padding(padding: EdgeInsets.fromLTRB(
          _mobileSearch ? 18 : 24, 18, _mobileSearch ? 18 : 24, 12),
          child: Column(children: [
            const OrchidSectionHeader(title: 'Browse Categories'),
            MusicCategoryGrid(labels: MusicCategoryGrid.genres, onSelect: _selectRecent),
          ])),
      ],
      ..._results(),
     ],
    ),
   );
  }

  Widget _emptySearch(String title, String detail, IconData icon) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 45),
    child: Column(children: [
      Icon(icon, size: 46, color: Theme.of(context).colorScheme.mutedForeground),
      const SizedBox(height: 14),
      Text(title, textAlign: TextAlign.center, style: const TextStyle(
        fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -.45)),
      const SizedBox(height: 6),
      Text(detail, textAlign: TextAlign.center,
        style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.mutedForeground)),
    ]),
  );

  List<Widget> _results() {
    final query = _controller.text.trim();
    if (query.isEmpty) {
      if (!_inLibrary || _recentSearches.isNotEmpty) return const [];
      return [
        _emptySearch('Search Your Library', 'Find songs, artists, albums, playlists, and downloads.',
          ios.CupertinoIcons.music_albums),
      ];
    }
    if (_youTubeOn) return _youTubeResults();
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
        ? (count == 0 ? 'No matches in your library' : null)
        : _status;
    if (status == 'No matches in your library' || status == 'No results found') {
      return [
        _emptySearch(status!, 'Try a different title or artist.', ios.CupertinoIcons.search),
        if (_inLibrary) Center(child: OrchidAdaptiveControls.button(
          onPressed: () => _setScope(false), child: const Text('Search Catalog'))),
      ];
    }
    return [
      if (status != null)
        Padding(padding:const EdgeInsets.symmetric(horizontal:20,vertical:6),
          child:Align(alignment:Alignment.centerLeft,
            child:Text(status).small().muted())),
      Padding(
        padding:EdgeInsets.fromLTRB(_mobileSearch ? 18 : 24,4,_mobileSearch ? 18 : 24,20),
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            if(_artistsOn && artists.isNotEmpty)...[
              if (_category == SearchCategory.artists || artists.length > 1)
                _section('Artists', SearchCategory.artists),
              if (_category == SearchCategory.artists || artists.length > 1)
                _artistShelf(artists)
              else
                _featuredArtistCard(artists.first),
            ],
            if(_tracksOn && tracks.isNotEmpty)...[
              _section('Songs', SearchCategory.tracks),
              ...(_showAllTracks ? tracks : tracks.take(15)).map(_trackTile),
              if(tracks.length > 15)
                _showMoreButton(
                  expanded:_showAllTracks,
                  onPressed:()=>setState(() => _showAllTracks = !_showAllTracks),
                ),
            ],
            if(_albumsOn && albums.isNotEmpty)...[
              _section('Albums', SearchCategory.albums),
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
              _section('Playlists', SearchCategory.playlists),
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
