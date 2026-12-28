import '../widgets/download_list.dart';
import '../widgets/browse_spotlight.dart';
import '../widgets/catalog_surfaces.dart';
import '../widgets/download_status.dart';
import 'dart:async';
import 'package:flutter/widgets.dart' as fw;
import '../services/spotify_service.dart';
import '../services/youtube_playlist.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import '../widgets/orchid_hover_zoom.dart';
import '../widgets/orchid_adaptive_controls.dart';

import '../models/addon.dart';
import '../services/addon_service.dart';
import '../services/music_library.dart';
import '../services/orchid_account.dart';
import '../services/player_service.dart';
import '../widgets/apple_cover.dart';
import '../widgets/artist_artwork.dart';
import 'music_detail_pages.dart';
import 'song_detail_screen.dart';
import '../widgets/orchid_style.dart';
import '../widgets/song_context_menu.dart';
import '../widgets/playlist_editor.dart';
import '../widgets/playlist_artwork.dart';
import '../widgets/orchid_detail_header.dart';
import '../widgets/content_drawer.dart';
import 'collaborative_playlists.dart';
import '../widgets/track_duration.dart';
import '../widgets/orchid_hover_menu.dart';
import '../widgets/mobile_catalog_header.dart';
import '../widgets/mobile_section_navigation.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoSearchTextField;

typedef LibraryLocation = ({String section, String? playlist, String? folder,
    String? artist, String? album});

class LibraryScreen extends StatefulWidget {
  final LibraryLocation? location;
  final Widget header;
  final MusicLibrary library;
  final OrchidAccount account;
  final PlayerService player;
  final AddonService addonService;
  final List<InstalledAddon> addons;
  final VoidCallback openExplore;
  final VoidCallback? openProfile;
  final ValueChanged<bool>? onDetailChanged;
  final bool active;
  final bool playlistsOnly;
  final String? selectedPlaylistId;
  final ValueChanged<String?>? onPlaylistSelected;
  /// Section chosen in the desktop sidebar. [sectionRequest] changes on every
  /// click, so choosing the open section again leaves its detail page.
  final String? section;
  final int sectionRequest;
  final ValueChanged<String>? onSectionChanged;
  const LibraryScreen({
    super.key,
    required this.header,
    required this.library,
    required this.account,
    required this.player,
    required this.addonService,
    required this.addons,
    required this.openExplore,
    this.openProfile,
    this.onDetailChanged,
    this.location,
    this.active = true,
    this.playlistsOnly = false,
    this.selectedPlaylistId,
    this.onPlaylistSelected,
    this.section,
    this.sectionRequest = 0,
    this.onSectionChanged,
  });
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _queryController = TextEditingController();
  final _librarySearchFocus = fw.FocusNode();
  String _view = 'Songs';
  String? _mobileSection;
  String? _mobilePlaylistId;
  bool _mobileSelecting = false;
  final Set<String> _mobileSelected = {};

  String _songSelectionKey(SavedSong song) =>
      '${song.artist.trim().toLowerCase()}|${song.title.trim().toLowerCase()}|${song.album?.trim().toLowerCase() ?? ''}';

  void _toggleMobileSelection(String key) => setState(() {
    if (!_mobileSelected.add(key)) _mobileSelected.remove(key);
  });

  void _leaveMobileSelection() => setState(() {
    _mobileSelecting = false;
    _mobileSelected.clear();
  });

  @override
  void initState() {
    super.initState();
    if (widget.section != null) _view = widget.section!;
    final location = widget.location;
    if (location == null) return;
    _mobileSection = location.section;
    _view = location.section == 'Playlists' ? 'Songs' : location.section;
    _mobilePlaylistId = location.playlist;
    _playlistFolderId = location.folder;
    _selectedAlbumKey = location.album;
    _selectedArtist = location.artist;
  }

  @override
  void didUpdateWidget(LibraryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final section = widget.section;
    if (section == null || (section == oldWidget.section &&
        widget.sectionRequest == oldWidget.sectionRequest)) {
      return;
    }
    _view = section;
    _selectedAlbumKey = null;
    _selectedArtist = null;
    _queryController.clear();
  }

  bool get _albumView => _view == 'Albums' || _view == 'Recently Added';

  bool get _compact => widget.location != null || OrchidStyle.iosDockClearance(context)>0;

  Future<void> _openMobileSection(String section, {String? playlist, String? folder,
      String? artist, String? album}) async {
    final detail = playlist != null || artist != null || album != null;
    if (detail) widget.onDetailChanged?.call(true);
    await pushMobileSection(context, (_) => LibraryScreen(
      location:(section:section, playlist:playlist, folder:folder, artist:artist, album:album),
      header:const SizedBox.shrink(), library:widget.library, account:widget.account,
      player:widget.player, addonService:widget.addonService, addons:widget.addons,
      openExplore:widget.openExplore, openProfile:widget.openProfile,
      onDetailChanged:widget.onDetailChanged,
    ),name:detail ? orchidAlbumRoute : null);
    if (mounted && detail) widget.onDetailChanged?.call(_selectedArtist != null);
  }

  void _openFolder(String id) {
    if (_compact) {
      _openMobileSection('Playlists',folder:id);
    } else {
      setState(()=>_playlistFolderId=id);
    }
  }

  void _selectMobilePlaylist(String? id) {
    if (id == null) {
      Navigator.of(context).maybePop();
    } else {
      _openMobileSection('Playlists',playlist:id);
    }
  }

  void _applyMobileSelection(Map<String, List<SavedSong>> albums) {
    if (_mobileSelected.isEmpty) return;
    if (_mobileSection == 'Artists') {
      final artists = _mobileSelected.toList();
      for (final artist in artists) {
        if (!widget.library.isArtistSaved(artist)) {
          widget.library.toggleArtistSaved(artist);
        }
      }
    } else {
      final songs = _mobileSection == 'Albums'
          ? <SavedSong>[
              for (final key in _mobileSelected) ...?albums[key],
            ]
          : widget.library.librarySongs
              .where((song) => _mobileSelected.contains(_songSelectionKey(song)))
              .toList();
      for (final song in songs) {
        widget.player.addToQueue(_track(song));
      }
    }
    _leaveMobileSelection();
  }

  Widget? _selectionAction(bool playlists, Map<String,List<SavedSong>> albums) {
    if (playlists) {
      return Semantics(label:'Create playlist or folder',button:true,
        child:OrchidAdaptiveControls.button(onPressed:_showMobilePlaylistAddMenu,
          child:const Icon(CupertinoIcons.plus,size:21)));
    }
    final hasItems = switch (_view) {
      'Artists' => widget.library.savedArtists.isNotEmpty || widget.library.librarySongs.isNotEmpty,
      'Albums' => albums.isNotEmpty,
      'Songs' => widget.library.librarySongs.isNotEmpty,
      _ => false,
    };
    if (!hasItems && !_mobileSelecting) return null;
    return OrchidAdaptiveControls.button(
      onPressed:()=>setState((){
        _mobileSelecting = !_mobileSelecting;
        _mobileSelected.clear();
      }),
      child:Text(_mobileSelecting ? 'Cancel' : 'Select'),
    );
  }

  Widget _selectionMark(String key) {
    final selected=_mobileSelected.contains(key);
    return Semantics(checked:selected,child:DecoratedBox(
      decoration: BoxDecoration(shape:BoxShape.circle,
        color:selected ? OrchidStyle.libraryAccent : Theme.of(context).colorScheme.background.withValues(alpha:.48),
        border:Border.all(color:selected ? const Color(0xEFFFFFFF) : Theme.of(context).colorScheme.mutedForeground,width:1.5)),
      child:SizedBox.square(dimension:21,child:selected
        ? const Icon(CupertinoIcons.check_mark,size:15,color:Color(0xFFFFFFFF)) : null),
    ));
  }

  Widget _mobileSelectionBar(Map<String, List<SavedSong>> albums) {
    if (!_mobileSelecting) return const SizedBox.shrink();
    final count = _mobileSelected.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: BrowseGlass(radius: 28, child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 4, 4, 4),
        child: Row(children: [
        Expanded(child: Text('$count selected',
          style: TextStyle(color: Theme.of(context).colorScheme.mutedForeground,
            fontSize: 13))),
        OrchidAdaptiveControls.button(
          onPressed: count == 0 ? null : () => _applyMobileSelection(albums),
          prominent: true,
          child: Text(_mobileSection == 'Artists'
              ? 'Follow selected' : 'Add to queue'),
        ),
      ]))),
    );
  }


  Widget _mobileLibraryLanding(BuildContext context) {
    final songs = widget.library.librarySongs;
    final artists = <String>{
      ...songs.map((song) => song.artist.trim().toLowerCase()),
      ...widget.library.savedArtists.keys.map((name) => name.trim().toLowerCase()),
    }..remove('');
    final albums = _libraryAlbums();
    final playlists = widget.library.visiblePlaylists;
    final entries = [
      (title: 'Playlists', count: playlists.length, icon: LucideIcons.listMusic),
      (title: 'Artists', count: artists.length, icon: LucideIcons.micVocal),
      (title: 'Albums', count: albums.length, icon: LucideIcons.library),
      (title: 'Songs', count: songs.length, icon: LucideIcons.music2),
      (title: 'Downloaded', count: widget.addonService.downloads.songs.length, icon: LucideIcons.download),
    ];
    final shortcuts = [
      ...playlists.where((playlist) => playlist.pinned),
      ...widget.library.savedPlaylists.where((playlist) => !playlist.pinned),
    ].take(6).toList();
    final portraits = widget.library.savedArtists.entries.take(6 - shortcuts.length).toList();
    final spaces = 6 - shortcuts.length - portraits.length;
    final morePlaylists = playlists.where((p) => p.songs.isNotEmpty && !shortcuts.contains(p))
        .take(shortcuts.isEmpty ? spaces : 0).toList();
    final showFavorites = widget.library.favorites.isNotEmpty && morePlaylists.length < spaces;
    final recent = <SavedSong>[];
    final seen = <String>{};
    // Library songs are stored newest first. Show one tile per album.
    for (final song in songs) {
      final key = song.album?.trim().isNotEmpty == true
          ? 'album:${_albumKey(song)}' : 'song:${song.key}';
      if (seen.add(key)) recent.add(song);
      if (recent.length == 8) break;
    }
    final avatar = widget.account.avatarUrl;
    return ListView(
      padding: EdgeInsets.fromLTRB(20,
        13 + MediaQuery.paddingOf(context).top, 20,
        OrchidStyle.iosDockClearance(context) + 20),
      children: [
        Row(children: [
          Expanded(child: Text('Library', style: TextStyle(
            fontSize: 37, letterSpacing: -1.1, fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.foreground,
          ))),
          CatalogGlassAction(CupertinoIcons.ellipsis, 'Library options', _showMobilePlaylistAddMenu),
          if (widget.openProfile != null) const SizedBox(width: 9),
          if (widget.openProfile != null)
            Semantics(
              button: true,
              label: 'Account settings',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.openProfile,
                child: BrowseGlass(child: SizedBox.square(dimension: 48, child: Center(
                  child: ClipOval(child: SizedBox.square(dimension: 40,
                    child: avatar == null ? _libraryAvatarFallback : Image.network(
                      avatar, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _libraryAvatarFallback),
                  )),
                ))),
              ),
            ),
        ]),
        const SizedBox(height: 17),
        if (shortcuts.isNotEmpty || morePlaylists.isNotEmpty || portraits.isNotEmpty || showFavorites) ...[
          _landingGrid(3, [
            if (showFavorites)
              _landingTile('Favorite Songs', _playlistArtwork(widget.library.favorites, favorite: true), () {
                _selectMobilePlaylist('favorites');
              }, centered: true),
            for (final playlist in [...shortcuts, ...morePlaylists])
              _landingTile(playlist.name, _playlistArtwork(playlist.songs), () {
                _selectMobilePlaylist(playlist.id);
              }, centered: true),
            for (final artist in portraits)
              _landingTile(artist.key, ClipOval(child: ArtistArtwork(
                artist: artist.key, fallbackUrl: artist.value, size: 110, radius: 0,
              )), () => openArtistPage(context,
                artist: artist.key, artwork: artist.value, account: widget.account,
                player: widget.player, library: widget.library, addons: widget.addons,
                addonService: widget.addonService), centered: true),
          ]),
          const SizedBox(height: 20),
        ],
        BrowseGlass(radius: 24, child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
          child: Column(children: [
        for (final entry in entries)
          Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openMobileSection(entry.title),
              child: Container(
                constraints: const BoxConstraints(minHeight: 51),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: entry == entries.last ? null : BoxDecoration(border: Border(
                  bottom: BorderSide(color: Theme.of(context).colorScheme.foreground.withValues(alpha: .10), width: .65),
                )),
                child: Row(children: [
                  SizedBox(width: 28, child: Icon(entry.icon, size: 22,
                    color: Theme.of(context).colorScheme.primary)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(entry.title, style: TextStyle(
                    fontSize: 17, color: Theme.of(context).colorScheme.foreground,
                    fontWeight: FontWeight.w500,
                  ))),
                  Text('${entry.count}', style: TextStyle(
                    fontSize: 13, color: Theme.of(context).colorScheme.mutedForeground,
                  )),
                  const SizedBox(width: 10),
                  Icon(LucideIcons.chevronRight, size: 17,
                    color: Theme.of(context).colorScheme.mutedForeground),
                ]),
              ),
            ),
          ),
        ]))),
        const SizedBox(height: 24),
        Text('Recently Added', style: TextStyle(
          color: Theme.of(context).colorScheme.foreground, fontWeight: FontWeight.w700,
          fontSize: 24, letterSpacing: -.5,
        )),
        const SizedBox(height: 12),
        if (recent.isEmpty)
          LibraryEmptyState(title: 'Make this library yours',
            hint: 'Save songs and albums to find them here.',
            action: 'Find music to add', onTap: widget.openExplore)
        else
          _landingGrid(2, [
            for (final song in recent)
              _landingTile(song.album?.trim().isNotEmpty == true ? song.album! : song.title,
                PlaylistArtwork([song], track: true, downloads: widget.addonService.downloads), () {
                  if (song.album?.trim().isNotEmpty == true) {
                    openAlbumPage(context, artist: song.artist, album: song.album!,
                      artwork: song.artwork, player: widget.player,
                      addonService: widget.addonService, addons: widget.addons,
                      library: widget.library);
                  } else {
                    _openSong(song);
                  }
                }, subtitle: song.artist),
          ]),
      ],
    );
  }

  Widget get _libraryAvatarFallback => ColoredBox(
    color: Theme.of(context).colorScheme.muted,
    child: const Icon(LucideIcons.user, color: OrchidStyle.libraryAccent, size: 19),
  );

  Widget _landingGrid(int columns, List<Widget> tiles) => LayoutBuilder(
    builder: (context, bounds) {
      const spacing = 10.0;
      final width = (bounds.maxWidth - spacing * (columns - 1)) / columns;
      return Wrap(spacing: spacing, runSpacing: 16, children: [
        for (final tile in tiles) SizedBox(width: width, child: tile),
      ]);
    },
  );

  Widget _landingTile(String title, Widget artwork, VoidCallback onTap, {
    String? subtitle, bool centered = false,
  }) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          AspectRatio(aspectRatio: 1, child: CatalogSleeve(
            radius: artwork is ClipOval ? 100 : 14, child: artwork,
          )),
          const SizedBox(height: 8),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: centered ? 15 : 16, fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.foreground)),
          if (subtitle != null)
            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.mutedForeground)),
        ],
      ),
    ),
  );

  String? _selectedAlbumKey;
  String? _selectedArtist;
  bool _followingOnly = false;
  String _playlistSort = 'Recents';
  String _playlistSize = 'M';
  String? _playlistFolderId;
  bool _reorderingPlaylists = false;
  String? _importingPlaylist;
  OverlayEntry? _mobilePlaylistAddMenu;

  void _closeMobilePlaylistAddMenu() {
    _mobilePlaylistAddMenu?.remove();
    _mobilePlaylistAddMenu?.dispose();
    _mobilePlaylistAddMenu = null;
  }

  void _showMobilePlaylistAddMenu() {
    _closeMobilePlaylistAddMenu();
    final screen = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top + (_mobileSection == null ? 65 : 60);
    const menuWidth = 230.0;
    final right = 18.0;
    final actions = <OrchidHoverAction>[
      OrchidHoverAction('New playlist', LucideIcons.listMusic, _newPlaylist),
      OrchidHoverAction('New folder', LucideIcons.folderPlus, _newFolder),
      if (_importingPlaylist == null) ...[
        OrchidHoverAction('Import Spotify playlist',
          LucideIcons.download, _spotifyImport),
        OrchidHoverAction('Import YouTube playlist',
          LucideIcons.listVideo, _youtubeImport),
      ],
    ];
    _mobilePlaylistAddMenu = OverlayEntry(builder: (context) => Stack(
      children: [
        Positioned.fill(child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _closeMobilePlaylistAddMenu,
        )),
        Positioned(
          top: top.clamp(8.0, screen.height - 218.0).toDouble(),
          right: right,
          width: menuWidth,
          child: OrchidGlassPanel(
            radius: 16,
            transparentOnDesktop: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final action in actions)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _closeMobilePlaylistAddMenu();
                      action.onSelected();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15, vertical: 13),
                      child: Row(children: [
                        Icon(action.icon, size: 18,
                          color: OrchidStyle.pink),
                        const SizedBox(width: 12),
                        Expanded(child: Text(action.label,
                          style: TextStyle(
                            fontSize: 14,
                            color: Theme.of(context).colorScheme.foreground,
                          ))),
                      ]),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ],
    ));
    Overlay.of(context).insert(_mobilePlaylistAddMenu!);
  }

  bool _mobilePlaylistListMode = false;

  Future<String?> _askName(String title, {String hint = 'Name'}) {
    final controller = TextEditingController();
    final result = Completer<String?>();
    late OverlayEntry entry;
    void finish(String? name) {
      if (result.isCompleted) return;
      entry.remove();
      entry.dispose();
      controller.dispose();
      result.complete(name);
    }
    entry = OverlayEntry(builder: (context) => Stack(children: [
      Positioned.fill(child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => finish(null),
        child: const ColoredBox(color: Color(0x99000000)),
      )),
      Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: OrchidGlassPanel(
          radius: 18, transparentOnDesktop: false,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title).large().semiBold(),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                placeholder: Text(hint),
                onSubmitted: (value) => finish(value.trim().isEmpty
                    ? null : value.trim()),
              ),
              const SizedBox(height: 16),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                OrchidAdaptiveControls.button(
                  onPressed: () => finish(null),
                  child: const Text('Cancel')),
                const SizedBox(width: 8),
                OrchidAdaptiveControls.button(
                  prominent: true,
                  onPressed: () => finish(controller.text.trim().isEmpty
                    ? null : controller.text.trim()),
                  child: const Text('Continue')),
              ]),
            ]),
          ),
        ),
      )),
    ]));
    Overlay.of(context).insert(entry);
    return result.future;
  }

  Future<void> _showPlaylistError(Object error,
      {String title = 'Spotify import unavailable'}) async {
    final result = Completer<void>();
    late OverlayEntry entry;
    void close() {
      if (result.isCompleted) return;
      entry.remove();
      entry.dispose();
      result.complete();
    }
    entry = OverlayEntry(builder: (context) => Stack(children: [
      Positioned.fill(child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: close,
        child: const ColoredBox(color: Color(0x99000000)),
      )),
      Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: OrchidGlassPanel(
          radius: 18, transparentOnDesktop: false,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title).large().semiBold(),
              const SizedBox(height: 12),
              Text('$error').small(),
              const SizedBox(height: 18),
              Align(alignment: Alignment.centerRight,
                child: OrchidAdaptiveControls.button(
                  prominent: true,
                  onPressed: close,
                  child: const Text('OK')),
              ),
            ]),
          ),
        ),
      )),
    ]));
    Overlay.of(context).insert(entry);
    await result.future;
  }

  void _openSharedPlaylists([MusicPlaylist? source]) {
    final library = widget.library;
    final account = widget.account;
    showContentDrawer(context, builder: (_) => CollaborativePlaylists(
      account: account,
      library: library,
      source: source,
      downloads: widget.addonService.downloads,
      play: (songs, index) {
        if (mounted) _playCollection(songs, start: index);
      },
    ));
  }

  Widget _sharedPlaylistsButton() => OrchidAdaptiveControls.button(
    onPressed: _openSharedPlaylists,
    child: const Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(LucideIcons.users, size: 17),
      SizedBox(width: 8),
      Text('Shared playlists'),
    ]),
  );

  Future<void> _editPlaylist(MusicPlaylist playlist) async {
    final draft = await showPlaylistEditor(context, playlist, widget.library.librarySongs,
      downloads: widget.addonService.downloads);
    if (!mounted || draft == null) return;
    try {
      await widget.library.editPlaylist(playlist, draft.name, draft.songs);
    } catch (error) {
      if (mounted) await _showPlaylistError(error, title: 'Could not save playlist');
    }
  }

  Future<void> _deletePlaylist(MusicPlaylist playlist) async {
    final confirmed = await confirmPlaylistDeletion(context, playlist.name);
    if (!mounted || confirmed != true || !widget.library.playlists.contains(playlist)) return;
    try {
      await widget.library.deletePlaylist(playlist);
    } catch (error) {
      if (mounted) await _showPlaylistError(error, title: 'Could not sync deletion');
    }
    if (!mounted) return;
    if (widget.playlistsOnly) {
      if (widget.selectedPlaylistId == playlist.id) widget.onPlaylistSelected?.call(null);
    } else if (_mobilePlaylistId == playlist.id) {
      _selectMobilePlaylist(null);
    }
  }

  Future<void> _newPlaylist() async {
    final name = await _askName('New playlist');
    if (name == null || !mounted) return;
    final folder = _playlistFolderId;
    try {
      await widget.library.createPlaylist(name, folderId: folder);
    } catch (error) {
      if (mounted) await _showPlaylistError(error, title: 'Could not sync playlist');
    }
  }

  Future<void> _newFolder() async {
    // Playlist folders are flat; newly created folders live at the root.
    final name = await _askName('New folder');
    if (name == null || !mounted) return;
    try {
      await widget.library.createPlaylistFolder(name);
      if (mounted && _playlistFolderId != null) {
        if (_compact) { Navigator.of(context).maybePop(); }
        else { setState(() => _playlistFolderId = null); }
      }
    } catch (error) {
      if (mounted) await _showPlaylistError(error, title: 'Could not sync folder');
    }
  }

  Future<void> _spotifyImport() => _importPlaylist('Spotify',
    'https://open.spotify.com/playlist/...',
    (link) => SpotifyService().importPublicPlaylist(link));

  Future<void> _youtubeImport() => _importPlaylist('YouTube',
    'https://www.youtube.com/playlist?list=...',
    YouTubePlaylistService().importPublicPlaylist);

  Future<void> _importPlaylist(String source, String hint,
      Future<PlaylistImport> Function(String) load) async {
    final folderId = _playlistFolderId;
    final link = await _askName('Import $source playlist', hint: hint);
    if (link == null || !mounted || _importingPlaylist != null) return;
    setState(() => _importingPlaylist = source);
    try {
      final imported = await load(link);
      if (!mounted) return;
      await widget.library.importPlaylist(
        imported.name, imported.songs,
        creator: imported.creator, folderId: folderId);
    } catch (error) {
      if (!mounted) return;
      await _showPlaylistError(error, title: '$source import unavailable');
    } finally {
      if (mounted) setState(() => _importingPlaylist = null);
    }
  }

  @override
  void dispose() {
    _closeMobilePlaylistAddMenu();
    _queryController.dispose();
    _librarySearchFocus.dispose();
    super.dispose();
  }

  void _openSong(SavedSong song) {
    showSongDetailDrawer(context,
      player:widget.player, addonService:widget.addonService,
      addons:widget.addons, library:widget.library,
      title:song.title, artist:song.artist,
      album:song.album, artworkUrl:song.artwork,
    );
  }

  Future<void> _playCollection(List<SavedSong> songs, {int start = 0}) async {
    if (songs.isEmpty) return;
    widget.player.setAddons(widget.addons);
    // Source-independent tracks: PlayerService looks for a matching stream
    // through whichever addons are currently installed.
    final queue = songs.map((song) => TrackResult(
      id: song.key,
      title: song.title,
      artist: song.artist,
      album: song.album,
      artworkUrl: song.artwork,
      duration: song.duration,
      sourceId: 'orchid-library',
      sourceName: 'Library',
    )).toList();
    try {
      await widget.player.playTrack(queue[start], fromQueue: queue);
    } catch (e) {
      debugPrint('[Orchid Library] Playlist playback failed: $e');
    }
  }

  TrackResult _track(SavedSong song) => TrackResult(
    id: song.key, title: song.title, artist: song.artist,
    album: song.album, artworkUrl: song.artwork, duration: song.duration,
    sourceId: 'orchid-library', sourceName: 'Library',
  );

  List<SavedSong> _filtered(List<SavedSong> songs) {
    final query = _queryController.text.trim().toLowerCase();
    final filtered = songs.where((song) =>
      query.isEmpty ||
      song.title.toLowerCase().contains(query) ||
      song.artist.toLowerCase().contains(query) ||
      (song.album ?? '').toLowerCase().contains(query)).toList();
    if (_view == 'Songs') {
      filtered.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    } else if (_view == 'Albums') {
      filtered.sort((a, b) {
        final primary = (a.album ?? '').toLowerCase().compareTo((b.album ?? '').toLowerCase());
        return primary != 0 ? primary : a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    } else {
      filtered.sort((a, b) {
        final primary = a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
        return primary != 0 ? primary : a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    }
    return filtered;
  }

  Widget _songRow(SavedSong song, int number, {MusicPlaylist? playlist,
      List<SavedSong>? collection}) {
    final mobile = _compact;
    final numbered = mobile && _selectedAlbumKey != null;
    var hovered = false;
    return StatefulBuilder(builder: (context, updateHover) => MouseRegion(
      onEnter: (_) => updateHover(() => hovered = true),
      onExit: (_) => updateHover(() => hovered = false),
      child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: OrchidHoverSurface(
        child: SongContextMenu(
        showMenuButton: !_mobileSelecting,
        track: _track(song), player: widget.player,
        library: widget.library, addonService: widget.addonService, addons: widget.addons, playlist: playlist,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_compact &&
                _mobileSelecting && _mobileSection == 'Songs') {
              _toggleMobileSelection(_songSelectionKey(song));
              return;
            }
            widget.player.setAddons(widget.addons);
            widget.player.playTrack(_track(song),
              fromQueue: collection?.map(_track).toList()).catchError((Object e) {
              debugPrint('[Orchid Library] Playback failed: $e');
            });
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            decoration: mobile ? BoxDecoration(border: Border(bottom:
              BorderSide(color: Theme.of(context).colorScheme.border, width: .5))) : null,
            padding: EdgeInsets.symmetric(vertical: 6, horizontal: mobile ? 0 : 8),
            child: Row(children: [
              if (!mobile || numbered || _mobileSelecting) ...[
              SizedBox(width: 30, child: Center(
                child: _compact &&
                    _mobileSelecting && _mobileSection == 'Songs'
                  ? _selectionMark(_songSelectionKey(song))
                  : hovered
                    ? const Icon(LucideIcons.play, size: 16)
                    : Text('$number').small().muted(),
              )),
              const SizedBox(width: 6),
              ],
              if (!numbered) ...[
                DownloadCover(widget.addonService.downloads, song, radius: 6,
                  fallback: AppleCover(artist: song.artist, name: song.title,
                    album: song.album, fallbackUrl: song.artwork,
                    placeholder: sleeveFallback(song.artist, song.title, song.album),
                    size: 44, radius: 6)),
                const SizedBox(width: 12),
              ],
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: mobile ? 16 : null,
                      fontWeight: mobile ? FontWeight.w500 : FontWeight.w600)),
                  if (!numbered) Text(song.artist,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14,
                          color: Theme.of(context).colorScheme.mutedForeground)),
                ],
              )),
              DownloadStatus(widget.addonService.downloads, song),
              if (MediaQuery.sizeOf(context).width >= 720) ...[
                const SizedBox(width: 14),
                SizedBox(width: 180, child: Text(
                  song.album?.isNotEmpty == true ? song.album! : 'Unknown album',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.mutedForeground))),
                const SizedBox(width: 14),
              ],
              if (!mobile) SizedBox(width: 64, child: Text(
                trackDurationLabel(song.duration) ?? '—',
                textAlign: TextAlign.end, style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.mutedForeground))),
              if (!_mobileSelecting) const SizedBox(width: 38),
            ]),
          ),
        ),
        ),
      ),
    )));
  }

  Widget _songList(List<SavedSong> songs, {MusicPlaylist? playlist,
      bool playlistOrder = false}) {
    if (playlistOrder) {
      if (songs.isEmpty && playlist != null) {
        return LibraryEmptyState(title: 'Start your playlist',
          hint: 'Choose songs, then drag them into the order you want.',
          action: 'Add songs from Library', onTap: () => _editPlaylist(playlist));
      }
      if (songs.isNotEmpty) {
        return Column(children: [
          for (var i = 0; i < songs.length; i++)
            _songRow(songs[i], i + 1, playlist: playlist, collection: songs),
        ]);
      }
    }
    if (songs.isEmpty) {
      return LibraryEmptyState(
        title: playlistOrder ? 'No favorites yet' : 'No saved songs yet',
        hint: playlistOrder ? 'Favorite a song from its menu to keep it here.' : 'Add songs to your library from the song menu.',
        icon: playlistOrder ? CupertinoIcons.heart : CupertinoIcons.music_note_2,
        action: 'Find music', onTap: widget.openExplore);
    }
    final items = _filtered(songs);
    if (items.isEmpty) {
      return const LibraryEmptyState(
        title: 'No matching songs', hint: 'Try another title, album, or artist.', icon: CupertinoIcons.search);
    }
    if (_view == 'Songs') {
      return Column(children: [
        for (var i = 0; i < items.length; i++)
          _songRow(items[i], i + 1, playlist: playlist),
      ]);
    }
    final groups = <String, List<SavedSong>>{};
    for (final song in items) {
      final key = _view == 'Albums'
        ? (song.album?.trim().isNotEmpty == true ? song.album!.trim() : 'Unknown album')
        : song.artist;
      groups.putIfAbsent(key, () => []).add(song);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final entry in groups.entries) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 24, 0, 10),
          child: Text(entry.key).large().semiBold(),
        ),
        for (final song in entry.value)
          _songRow(song, items.indexOf(song) + 1, playlist: playlist),
      ],
    ]);
  }

  Widget _libraryTools() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (OrchidStyle.isIOS)
        BrowseGlass(radius: 23, child: CupertinoSearchTextField(
          backgroundColor: const Color(0x00000000),
          controller:_queryController,focusNode:_librarySearchFocus,
          placeholder:'Search your library',
          style:DefaultTextStyle.of(context).style.copyWith(fontSize:17,color:Theme.of(context).colorScheme.foreground),
          placeholderStyle:DefaultTextStyle.of(context).style.copyWith(fontSize:17,color:Theme.of(context).colorScheme.mutedForeground),
          padding:const EdgeInsets.symmetric(vertical:11,horizontal:6),
          borderRadius:BorderRadius.circular(22),
          onChanged:(_)=>setState((){}),
        ))
      else OrchidGlassPanel(
        radius: 14,
        transparentOnDesktop: false,
        child: SizedBox(
          height: 46,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Icon(LucideIcons.search,
                size: 18, color: Theme.of(context).colorScheme.mutedForeground),
              const SizedBox(width: 12),
              Expanded(
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _queryController,
                  builder: (context, value, _) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      if (value.text.isEmpty)
                        IgnorePointer(
                          child: Text('Search your library…',
                            style: TextStyle(
                              fontSize: 15,
                              color: Theme.of(context).colorScheme.mutedForeground,
                            ),
                          ),
                        ),
                      fw.EditableText(
                        controller: _queryController,
                        focusNode: _librarySearchFocus,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.foreground,
                          fontSize: 15,
                          height: 1.25,
                        ),
                        cursorColor: Theme.of(context).colorScheme.primary,
                        backgroundCursorColor: Theme.of(context).colorScheme.primary,
                        selectionColor: Theme.of(context).colorScheme.primary.withValues(alpha: .25),
                        maxLines: 1,
                        keyboardType: fw.TextInputType.text,
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ),
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _queryController,
                builder: (context, value, _) => value.text.isEmpty
                  ? const SizedBox.shrink()
                  : GestureDetector(
                      onTap: () {
                        _queryController.clear();
                        setState(() {});
                        _librarySearchFocus.requestFocus();
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(LucideIcons.x,
                          size: 16, color: Theme.of(context).colorScheme.mutedForeground),
                      ),
                    ),
              ),
            ]),
          ),
        ),
      ),
      if (!_compact) ...[
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final view in [
            if (widget.section != null) 'Recently Added',
            'Songs', 'Albums', 'Artists', 'Downloaded'])
            OrchidAdaptiveControls.button(
              prominent: _view == view,
              onPressed: () {
                // Keep the sidebar selection in step when it owns the section.
                if (widget.section != null && widget.onSectionChanged != null) {
                  widget.onSectionChanged!(view);
                } else {
                  setState(() => _view = view);
                }
              },
              child: Text(view),
            ),
        ]),
      ],
    ],
  );

  Widget _playlistArtwork(List<SavedSong> songs, {bool favorite = false}) =>
      PlaylistArtwork(songs, favorite: favorite, downloads: widget.addonService.downloads);

  Widget _playlistButton(String name, List<SavedSong> songs,
      VoidCallback action, {bool favorite = false, MusicPlaylist? playlist}) =>
    OrchidHoverMenu(
      actions: [
        OrchidHoverAction('Open playlist', LucideIcons.listMusic, action),
        if (playlist != null)
          OrchidHoverAction(widget.library.isPlaylistSaved(playlist)
            ? 'Remove from Library' : 'Add to Library',
            LucideIcons.library, () => widget.library.togglePlaylistSaved(playlist)),
        if (playlist != null)
          OrchidHoverAction(playlist.pinned ? 'Unpin from Home' : 'Pin to Home',
            LucideIcons.pin, () => widget.library.setPlaylistPinned(
              playlist, !playlist.pinned)),
        if (playlist != null && playlist.folderId != null)
          OrchidHoverAction('Remove from folder', LucideIcons.folderMinus,
            () => widget.library.movePlaylistToFolder(playlist, null)),
        if (playlist != null)
          for (final folder in widget.library.playlistFolders)
            OrchidHoverAction('Move to ${folder.name}', LucideIcons.folder,
              () => widget.library.movePlaylistToFolder(playlist, folder.id)),
      ],
      child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: action,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: OrchidHoverZoom(
                child: _playlistArtwork(songs, favorite: favorite))),
          ),
          const SizedBox(height: 8),
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis).semiBold(),
          Text('${songs.length} songs', maxLines: 1,
            overflow: TextOverflow.ellipsis).small().muted(),
        ]),
      ),
    ),
  );


  /// Album identity includes the artist so same-titled albums stay separate.
  String _albumKey(SavedSong song) =>
      '${song.artist.trim().toLowerCase()}|'
      '${(song.album ?? '').trim().toLowerCase()}';

  Map<String, List<SavedSong>> _libraryAlbums() {
    final groups = <String, List<SavedSong>>{};
    for (final song in widget.library.librarySongs) {
      if (song.album?.trim().isNotEmpty != true) continue;
      groups.putIfAbsent(_albumKey(song), () => []).add(song);
    }
    return groups;
  }

  Widget _albumsGrid(Map<String, List<SavedSong>> albums) {
    final query = _selectedArtist == null
        ? _queryController.text.trim().toLowerCase() : '';
    final entries = albums.entries.where((entry) {
      final song = entry.value.first;
      return query.isEmpty ||
          song.album!.toLowerCase().contains(query) ||
          song.artist.toLowerCase().contains(query) ||
          entry.value.any((track) => track.title.toLowerCase().contains(query));
    }).toList();
    // Library songs are stored newest first, so this view keeps their order.
    if (_view != 'Recently Added') {
      entries.sort((a, b) {
        final first = a.value.first;
        final second = b.value.first;
        final compare = first.album!.toLowerCase().compareTo(
          second.album!.toLowerCase());
        return compare != 0 ? compare :
          first.artist.toLowerCase().compareTo(second.artist.toLowerCase());
      });
    }

    if (entries.isEmpty) {
      return LibraryEmptyState(
        title: _queryController.text.isEmpty ? 'No saved albums yet' : 'No matching albums',
        hint: _queryController.text.isEmpty ? 'Save a song to see its album here.' : 'Try another album or artist.',
        icon: CupertinoIcons.music_albums);
    }
    return LayoutBuilder(builder: (context, constraints) {
      const gap = 12.0;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: entries.length,
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 210,
          crossAxisSpacing: gap,
          mainAxisSpacing: 18,
          childAspectRatio: .78,
        ),
        itemBuilder: (context, index) {
          final entry = entries[index];
          final song = entry.value.first;
          return MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (_compact &&
                    _mobileSelecting && _mobileSection == 'Albums') {
                  _toggleMobileSelection(entry.key);
                } else {
                  if (_compact) {
                    _openMobileSection(_mobileSection ?? 'Albums',artist:_selectedArtist,album:entry.key);
                    return;
                  }
                  setState(() => _selectedAlbumKey = entry.key);
                  widget.onDetailChanged?.call(true);
                }
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Stack(children: [
                    Positioned.fill(child: LayoutBuilder(builder: (context, size) =>
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: DownloadCover(widget.addonService.downloads, song, size: size.maxWidth, radius: 0, fallback: AppleCover(
                          artist: song.artist,
                          name: song.album!,
                          isAlbum: true,
                          fallbackUrl: song.artwork,
                          placeholder: sleeveFallback(song.artist, song.title, song.album),
                          size: size.maxWidth,
                          radius: 0, zoomOnHover: true)),
                      ),
                    )),
                    if (_mobileSelecting && _mobileSection == 'Albums')
                      Positioned(top: 8, right: 8,
                        child: _selectionMark(entry.key)),
                  ])),
                  const SizedBox(height: 8),
                  Text(song.album!, maxLines: 1,
                    overflow: TextOverflow.ellipsis).semiBold(),
                  const SizedBox(height: 3),
                  Text(song.artist, maxLines: 1,
                    overflow: TextOverflow.ellipsis).small().muted(),
                ],
              ),
            ),
          );
        },
      );
    });
  }

  Widget _mobileCollection({required List<SavedSong> songs, required String title,
      required Widget artwork, String? artist, Widget? menu}) {
    final side = (MediaQuery.sizeOf(context).width * .68).clamp(150.0, 345.0);
    return MobileAlbumHeader(
      title: title, artist: artist ?? '',
      openArtist: artist == null ? null : () => openArtistPage(context,
        artist: artist, account: widget.account, player: widget.player,
        addonService: widget.addonService, addons: widget.addons, library: widget.library),
      metadata: '${songs.length} ${songs.length == 1 ? 'song' : 'songs'}',
      cover: ClipRRect(borderRadius: BorderRadius.circular(11),
        child: SizedBox.square(dimension: side, child: artwork)),
      play: songs.isEmpty ? null : () => _playCollection(songs),
      shuffle: songs.isEmpty ? null : () => _playCollection([...songs]..shuffle()),
      enqueue: songs.isEmpty ? null : () {
        for (final song in songs) {
          widget.player.addToQueue(_track(song));
        }
      },
      trailing: menu,
    );
  }

  Widget _savedAlbumDetail(List<SavedSong> songs) {
    final album = songs.first;
    if (_compact) {
      return Column(children: [
        _mobileCollection(songs: songs, title: album.album!, artist: album.artist,
          artwork: DownloadCover(widget.addonService.downloads, album, size: 320, radius: 0,
            fallback: AppleCover(artist: album.artist, name: album.album!,
              isAlbum: true, fallbackUrl: album.artwork, placeholder: sleeveFallback(album.artist, album.title, album.album), size: 320, radius: 0))),
        const SizedBox(height: 20),
        for (var i = 0; i < songs.length; i++) _songRow(songs[i], i + 1),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!_compact)
          Align(alignment: Alignment.centerLeft,
            child: IconButton.ghost(
              onPressed: () => setState(() => _selectedAlbumKey = null),
              icon: const Icon(LucideIcons.arrowLeft))),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, bounds) {
          final artwork = SizedBox(
            width: 168, height: 168,
            child: ClipRRect(borderRadius: BorderRadius.circular(13),
              child: DownloadCover(widget.addonService.downloads, album, size: 168, radius: 0,
                fallback: AppleCover(artist: album.artist, name: album.album!,
                  isAlbum: true, fallbackUrl: album.artwork, placeholder: sleeveFallback(album.artist, album.title, album.album), size: 168, radius: 0))),
          );
          final info = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Album').small().muted(),
              const SizedBox(height: 6),
              Text(album.album!).x2Large().semiBold(),
              const SizedBox(height: 7),
              Text(album.artist).muted(),
              const SizedBox(height: 4),
              Text('${songs.length} saved ${songs.length == 1 ? 'song' : 'songs'}')
                .small().muted(),
              const SizedBox(height: 16),
              OrchidAdaptiveControls.button(
                prominent: true,
                onPressed: () => _playCollection(songs),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(LucideIcons.play, size: 17),
                  SizedBox(width: 8),
                  Text('Play all'),
                ]),
              ),
            ],
          );
          if (bounds.maxWidth < 530) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [artwork, const SizedBox(height: 18), info]);
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [artwork, const SizedBox(width: 22), Expanded(child: info)]);
        }),
        const SizedBox(height: 28),
        for (var i = 0; i < songs.length; i++) _songRow(songs[i], i + 1),
      ],
    );
  }


  Widget _savedArtistDetail(String artist, List<SavedSong> songs,
      Map<String, List<SavedSong>> albums) {
    final art = widget.library.savedArtists[artist];
    final artistAlbums = <String, List<SavedSong>>{
      for (final entry in albums.entries)
        if (entry.value.first.artist.trim().toLowerCase() ==
            artist.trim().toLowerCase()) entry.key: entry.value,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!_compact)
          Align(alignment: Alignment.centerLeft,
            child: IconButton.ghost(
              onPressed: () => setState(() {
                _selectedArtist = null;
                _selectedAlbumKey = null;
              }),
              icon: const Icon(LucideIcons.arrowLeft))),
        if (_compact)
          MobileArtistHeader(artist: artist, artwork: art,
            play: songs.isEmpty ? null : () => _playCollection(songs), radio: null,
            discography: () => openArtistPage(context, artist: artist, artwork: art,
              account: widget.account, player: widget.player, addonService: widget.addonService,
              addons: widget.addons, library: widget.library),
            follow: CatalogGlassAction(widget.library.isArtistSaved(artist)
                ? CupertinoIcons.star_fill : CupertinoIcons.star,
              widget.library.isArtistSaved(artist) ? 'Unfollow artist' : 'Follow artist',
              () => widget.library.toggleArtistSaved(artist, artwork: art)),
          )
        else LayoutBuilder(builder: (context, bounds) {
          final artwork = ArtistArtwork(
            artist: artist, fallbackUrl: art, size: 168, radius: 84);
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Artist').small().muted(),
              const SizedBox(height: 6),
              Text(artist).x2Large().semiBold(),
              const SizedBox(height: 7),
              Text('${artistAlbums.length} saved albums · '
                '${songs.length} saved ${songs.length == 1 ? 'song' : 'songs'}')
                  .small().muted(),
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: [
                OrchidAdaptiveControls.button(
                  prominent: true,
                  onPressed: songs.isEmpty ? null : () => _playCollection(songs),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(LucideIcons.play, size: 17),
                    SizedBox(width: 8), Text('Play all'),
                  ]),
                ),
                OrchidAdaptiveControls.button(
                  onPressed: () => openArtistPage(context,
                    artist: artist, artwork: art, account: widget.account,
                    player: widget.player, addonService: widget.addonService,
                    addons: widget.addons, library: widget.library),
                  child: const Text('View full discography'),
                ),
              ]),
            ],
          );
          if (bounds.maxWidth < 530) {
            return Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [artwork, const SizedBox(height: 18), details]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            artwork, const SizedBox(width: 22), Expanded(child: details),
          ]);
        }),
        const SizedBox(height: 30),
        const OrchidSectionHeader(title: 'Saved Albums'),
        const SizedBox(height: 14),
        _albumsGrid(artistAlbums),
        const SizedBox(height: 28),
        const OrchidSectionHeader(title: 'Saved Songs'),
        const SizedBox(height: 12),
        if (songs.isEmpty)
          const Text('No songs from this artist in your library yet.').muted()
        else
          for (var i = 0; i < songs.length; i++)
            _songRow(songs[i], i + 1),
      ],
    );
  }

  Widget _savedArtistsGrid() {
    final query = _queryController.text.trim().toLowerCase();
    final allArtists = <String, String>{};
    if (!_followingOnly) {
      for (final song in widget.library.librarySongs) {
        final artist = song.artist.trim();
        if (artist.isNotEmpty) {
          allArtists.putIfAbsent(artist.toLowerCase(), () => artist);
        }
      }
    }
    for (final artist in widget.library.savedArtists.keys) {
      final name = artist.trim();
      if (name.isNotEmpty) {
        allArtists.putIfAbsent(name.toLowerCase(), () => name);
      }
    }
    final artists = allArtists.values
        .where((name) => name.toLowerCase().contains(query)).toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      OrchidAdaptiveControls.button(
        prominent: _followingOnly,
        onPressed: () => setState(() => _followingOnly = !_followingOnly),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(_followingOnly ? LucideIcons.check : LucideIcons.users, size: 16),
          const SizedBox(width: 8),
          const Text('Following only'),
        ]),
      ),
      const SizedBox(height: 16),
      if (artists.isEmpty)
        LibraryEmptyState(title: _followingOnly ? 'No followed artists' : 'No artists found',
          hint: 'Follow artists or save their music to see them here.',
          icon: CupertinoIcons.person_2)
      else
        LayoutBuilder(builder: (context, bounds) {
      final compact = _compact;
      final columns = (bounds.maxWidth / (compact ? 150 : 165))
          .floor().clamp(2, 7).toInt();
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: artists.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: compact ? 16 : 12,
          mainAxisSpacing: compact ? 24 : 18,
          childAspectRatio: compact ? .9 : .82),
        itemBuilder: (context, index) {
          final artist = artists[index];
          final savedSongCount = widget.library.librarySongs.where((song) =>
            song.artist.trim().toLowerCase() == artist.toLowerCase()).length;
          return OrchidHoverMenu(
            showHoverButton: false,
            actions: [OrchidHoverAction(
              widget.library.isArtistSaved(artist)
                  ? 'Unfollow artist' : 'Follow artist',
              LucideIcons.library,
              () => widget.library.toggleArtistSaved(artist))],
            child: GestureDetector(
              onTap: () {
                if (compact && _mobileSelecting && _mobileSection == 'Artists') {
                  _toggleMobileSelection(artist);
                } else {
                  if (_compact) {
                    _openMobileSection('Artists',artist:artist);
                    return;
                  }
                  setState(() {
                    _selectedArtist = artist;
                    _selectedAlbumKey = null;
                  });
                  widget.onDetailChanged?.call(true);
                }
              },
              child: Column(children: [
                Expanded(child: LayoutBuilder(builder: (context, bounds) {
                  final available = bounds.maxWidth < bounds.maxHeight
                      ? bounds.maxWidth : bounds.maxHeight;
                  final diameter = available;
                  return Center(child: ClipOval(
                    child: ArtistArtwork(artist: artist, size: diameter,
                      radius: diameter / 2, zoomOnHover: true),
                  ));
                })),
                const SizedBox(height: 8),
                if (compact && _mobileSelecting && _mobileSection == 'Artists')
                  _selectionMark(artist),
                Text(artist, maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 15 : 14,
                    fontWeight: FontWeight.w600,
                  )),
                const SizedBox(height: 3),
                Text('$savedSongCount ${savedSongCount == 1 ? 'song' : 'songs'}',
                  maxLines: 1, overflow: TextOverflow.ellipsis).small().muted(),
              ]),
            ),
          );
        },
      );
    }),
    ]);
  }

  List<MusicPlaylist> _sortedPlaylists(List<MusicPlaylist> playlists) {
    final result = playlists.where((p) =>
      _playlistFolderId == null || p.folderId == _playlistFolderId).toList();
    switch (_playlistSort) {
      case 'Recently Added':
        result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case 'Recents':
        result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      case 'Alphabetical':
        result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      case 'Creator':
        result.sort((a, b) {
          final byCreator = a.creator.toLowerCase().compareTo(b.creator.toLowerCase());
          return byCreator != 0 ? byCreator :
              a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      case 'Custom Order':
        break;
    }
    return result;
  }

  Widget _playlistFolderCard(PlaylistFolder folder, int count) =>
    OrchidHoverMenu(
      showHoverButton: false,
      actions: [
        OrchidHoverAction('Open folder', LucideIcons.folderOpen,
          () => _openFolder(folder.id)),
        OrchidHoverAction('Rename folder', LucideIcons.pencil, () async {
          final name = await _askName('Rename ${folder.name}');
          if (name != null) await widget.library.renamePlaylistFolder(folder, name);
        }),
        OrchidHoverAction('Delete folder', LucideIcons.trash2,
          () => widget.library.deletePlaylistFolder(folder)),
      ],
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openFolder(folder.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: OrchidHoverZoom(
                    child: ColoredBox(
                      color: const Color(0xFF362843),
                    child: Center(child: LayoutBuilder(
                      builder: (context, bounds) => Icon(
                        LucideIcons.folder,
                        size: (bounds.maxWidth * .44).clamp(26.0, 88.0),
                        color: OrchidStyle.accentSoft,
                      ),
                    )),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(folder.name, maxLines: 1,
                overflow: TextOverflow.ellipsis).semiBold(),
              Text('$count ${count == 1 ? 'playlist' : 'playlists'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis).small().muted(),
            ],
          ),
        ),
      ),
    );

  Widget _playlistsGrid(List<MusicPlaylist> playlists) {
    final filtered = _sortedPlaylists(playlists);
    final folders = _playlistFolderId == null
        ? widget.library.playlistFolders : <PlaylistFolder>[];
    // Fixed maximum tile widths make S and M visibly different even on
    // narrower desktop windows, unlike floor-based column counts.
    final tileWidth = switch (_playlistSize) {
      'S' => 112.0,
      'L' => 226.0,
      'XL' => 282.0,
      _ => 172.0,
    };
    return LayoutBuilder(builder: (context, bounds) {
      const gap = 12.0;
      if (_reorderingPlaylists && _playlistSort == 'Custom Order') {
        return fw.ReorderableList(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: filtered.length,
          onReorderItem: (oldIndex, newIndex) {
            if (oldIndex == newIndex) return;
            final moving = filtered[oldIndex];
            final reordered = [...filtered]..removeAt(oldIndex);
            reordered.insert(newIndex, moving);
            widget.library.applyPlaylistOrder(reordered);
          },
          itemBuilder: (context, index) {
            final p = filtered[index];
            return fw.ReorderableDragStartListener(
              key: fw.ValueKey(p.id),
              index: index,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  SizedBox(width: 48, height: 48,
                    child: _playlistArtwork(p.songs)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name).semiBold(),
                      Text('${p.songs.length} songs').small().muted(),
                    ])),
                  const Icon(LucideIcons.gripVertical),
                ]),
              ),
            );
          },
        );
      }
      // Wrap respects the requested size directly without stretching cards
      // to fill every column. Folders are first-class grid items.
      return Wrap(
        spacing: gap,
        runSpacing: 18,
        children: [
          for (final folder in folders)
            SizedBox(
              width: tileWidth,
              height: tileWidth + 50,
              child: _playlistFolderCard(folder, playlists
                .where((p) => p.folderId == folder.id).length),
            ),
          for (final playlist in filtered)
            SizedBox(
              width: tileWidth,
              height: tileWidth + 50,
              child: _playlistButton(playlist.name, playlist.songs,
                () => widget.playlistsOnly
                    ? widget.onPlaylistSelected?.call(playlist.id)
                    : _selectMobilePlaylist(playlist.id),
                playlist: playlist),
            ),
        ],
      );
    });
  }

  Widget _playlistShortcut(String title, Widget artwork, VoidCallback open, {int? count}) =>
    Semantics(button: true, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: open,
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          SizedBox.square(dimension: 50, child: CatalogSleeve(radius: 12, child: artwork)),
          const SizedBox(width: 14),
          Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
          if (count != null) ...[
            Text('$count').small().muted(),
            const SizedBox(width: 9),
          ],
          Icon(CupertinoIcons.chevron_forward, size: 16, color: Theme.of(context).colorScheme.mutedForeground),
        ]))));

  Widget _mobilePlaylistsContent(List<MusicPlaylist> playlists) {
    final sorted = _sortedPlaylists(playlists);
    final folders = _playlistFolderId == null
        ? widget.library.playlistFolders : <PlaylistFolder>[];
    final entries = <({PlaylistFolder? folder, MusicPlaylist? playlist})>[
      for (final folder in folders) (folder: folder, playlist: null),
      for (final playlist in sorted) (folder: null, playlist: playlist),
    ];

    Widget item(({PlaylistFolder? folder, MusicPlaylist? playlist}) entry) {
      final folder = entry.folder;
      if (folder != null) {
        return _playlistFolderCard(folder,
          playlists.where((playlist) => playlist.folderId == folder.id).length);
      }
      final playlist = entry.playlist!;
      return _playlistButton(playlist.name, playlist.songs,
        () => _selectMobilePlaylist(playlist.id), playlist: playlist);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (_playlistFolderId == null) ...[
        BrowseGlass(radius: 23, child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
          child: Column(children: [
            _playlistShortcut('Favorite Songs', _playlistArtwork(widget.library.favorites, favorite: true),
              () => _selectMobilePlaylist('favorites'), count: widget.library.favorites.length),
            Container(height: .65, margin: const EdgeInsets.only(left: 64),
              color: Theme.of(context).colorScheme.foreground.withValues(alpha: .12)),
            _playlistShortcut('Shared playlists', const PlaylistArtwork([], shared: true), _openSharedPlaylists),
          ]),
        )),
        const SizedBox(height: 22),
      ],
      Row(children: [
        Expanded(child: Text(_playlistFolderId == null ? 'My playlists' : 'Playlists',
          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700, letterSpacing: -.6))),
        BrowseGlass(radius: 23, child: Row(mainAxisSize: MainAxisSize.min, children: [
          OrchidHoverMenu(
            showHoverButton: false, openOnTap: true,
            actions: [
              for (final sort in const ['Recents', 'Recently Added', 'Alphabetical', 'Creator', 'Custom Order'])
                OrchidHoverAction(sort, LucideIcons.arrowDownUp,
                  () => setState(() => _playlistSort = sort)),
            ],
            child: Semantics(label: 'Sort by $_playlistSort', button: true,
              child: const SizedBox.square(dimension: 46, child: Icon(CupertinoIcons.arrow_up_arrow_down, size: 19))),
          ),
          Container(width: .7, height: 20, color: Theme.of(context).colorScheme.foreground.withValues(alpha: .18)),
          Semantics(button: true, label: _mobilePlaylistListMode ? 'Grid view' : 'List view',
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => setState(() =>
                _mobilePlaylistListMode = !_mobilePlaylistListMode),
              child: SizedBox.square(dimension: 46,
                child: Icon(_mobilePlaylistListMode ? CupertinoIcons.square_grid_2x2 : CupertinoIcons.list_bullet, size: 20)))),
        ])),
      ]),
      const SizedBox(height: 14),
      if (entries.isEmpty) LibraryEmptyState(
        title: _playlistFolderId == null ? 'No playlists yet' : 'This folder is empty',
        hint: 'Collect songs for any mood or moment.', action: 'New playlist', onTap: _newPlaylist),
      if (_mobilePlaylistListMode)
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (entry.folder != null) {
                  _openFolder(entry.folder!.id);
                } else if (entry.playlist != null) {
                  _selectMobilePlaylist(entry.playlist!.id);
                }
              },
              child: Row(children: [
                SizedBox(width: 66, height: 66,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: entry.playlist != null
                        ? _playlistArtwork(entry.playlist!.songs)
                        : const ColoredBox(
                            color: Color(0xFF40334C),
                            child: Icon(LucideIcons.folder,
                              color: OrchidStyle.accentSoft),
                          ),
                  )),
                const SizedBox(width: 13),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.playlist?.name ?? entry.folder!.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(entry.playlist != null
                      ? '${entry.playlist!.songs.length} songs'
                      : 'Folder',
                      style: TextStyle(
                        fontSize: 13, color: Theme.of(context).colorScheme.mutedForeground)),
                  ],
                )),
                Icon(LucideIcons.chevronRight, size: 18,
                  color: Theme.of(context).colorScheme.mutedForeground),
              ]),
            ),
          )
      else
        LayoutBuilder(builder: (context, bounds) {
          const spacing = 16.0;
          final tileWidth = (bounds.maxWidth - spacing) / 2;
          return Wrap(
            spacing: spacing,
            runSpacing: 22,
            children: [
              for (final entry in entries)
                SizedBox(
                  width: tileWidth,
                  height: tileWidth + 48,
                  child: item(entry),
                ),
            ],
          );
        }),
    ]);
  }

  Widget _playlistsToolbar() {
    final folders = widget.library.playlistFolders;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OrchidHoverMenu(
            showHoverButton: false, openOnTap: true,
            actions: [
              for (final sort in const [
                'Recents', 'Recently Added', 'Alphabetical',
                'Creator', 'Custom Order',
              ])
                OrchidHoverAction(sort, LucideIcons.arrowDownUp,
                  () => setState(() {
                    _playlistSort = sort;
                    _reorderingPlaylists = false;
                  })),
            ],
            child: _playlistToolbarChip(LucideIcons.arrowDownUp, _playlistSort),
          ),
          _sharedPlaylistsButton(),
          if (_playlistSort == 'Custom Order')
            OrchidAdaptiveControls.button(
              prominent: _reorderingPlaylists,
              onPressed: () => setState(() =>
                _reorderingPlaylists = !_reorderingPlaylists),
              child: Text(_reorderingPlaylists ? 'Done' : 'Reorder'),
            ),
          OrchidHoverMenu(
            showHoverButton: false, openOnTap: true,
            actions: [
              for (final size in const ['S', 'M', 'L', 'XL'])
                OrchidHoverAction(size, LucideIcons.layoutGrid,
                  () => setState(() => _playlistSize = size)),
            ],
            child: _playlistToolbarChip(LucideIcons.layoutGrid,
              'Size: $_playlistSize'),
          ),
          OrchidAdaptiveControls.button(
            onPressed: _importingPlaylist == null ? _spotifyImport : null,
            child: Text(_importingPlaylist == 'Spotify' ? 'Importing…' : 'Import Spotify'),
          ),
          OrchidAdaptiveControls.button(
            onPressed: _importingPlaylist == null ? _youtubeImport : null,
            child: Text(_importingPlaylist == 'YouTube' ? 'Importing…' : 'Import YouTube playlist'),
          ),
          if (_playlistFolderId == null)
            OrchidAdaptiveControls.button(
              onPressed: _newFolder, child: const Text('New Folder')),
          OrchidAdaptiveControls.button(
            prominent: true, onPressed: _newPlaylist,
            child: const Text('New')),
        ],
      ),
      if (_playlistFolderId != null) ...[
        const SizedBox(height: 14),
        OrchidAdaptiveControls.button(
          onPressed: () => setState(() => _playlistFolderId = null),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(LucideIcons.arrowLeft, size: 16),
            const SizedBox(width: 8),
            Text(folders.where((f) => f.id == _playlistFolderId)
                .map((f) => f.name).firstOrNull ?? 'All playlists'),
          ]),
        ),
      ],
    ]);
  }

  Widget _playlistToolbarChip(IconData icon, String label) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: Theme.of(context).colorScheme.muted,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16), const SizedBox(width: 7),
        Text(label), const SizedBox(width: 5),
        const Icon(LucideIcons.chevronDown, size: 14),
      ]),
    );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.library, widget.addonService.downloads]),
    builder: (context, _) {
      final playlists = widget.library.visiblePlaylists;
      final albums = _libraryAlbums();
      final activeAlbumSongs = albums[_selectedAlbumKey];
      final selectedArtist = _selectedArtist;
      final activeArtist = selectedArtist != null &&
          (widget.library.isArtistSaved(selectedArtist) ||
            widget.library.librarySongs.any((song) =>
              song.artist.trim().toLowerCase() ==
                  selectedArtist.trim().toLowerCase()))
          ? selectedArtist : null;
      final artistSongs = activeArtist == null ? <SavedSong>[] :
          widget.library.librarySongs.where((song) =>
            song.artist.trim().toLowerCase() ==
                activeArtist.trim().toLowerCase()).toList();
      final mobile = _compact;
      if (mobile && !widget.playlistsOnly && _mobileSection == null) {
        return _mobileLibraryLanding(context);
      }
      final showingPlaylists = widget.playlistsOnly ||
          (mobile && _mobileSection == 'Playlists');
      final id = widget.playlistsOnly
          ? widget.selectedPlaylistId : _mobilePlaylistId;
      MusicPlaylist? activePlaylist;
      if (id != null && id != 'favorites') {
        for (final playlist in playlists) {
          if (playlist.id == id) {
            activePlaylist = playlist;
            break;
          }
        }
      }
      final selected = id == 'favorites' || activePlaylist != null;
      final selectedSongs = id == 'favorites'
        ? widget.library.favorites
        : activePlaylist?.songs ?? <SavedSong>[];
      final selectedTitle = id == 'favorites'
        ? 'Favorite Songs' : activePlaylist?.name ?? 'Playlists';
      final collection = mobile && (selected || activeAlbumSongs != null || activeArtist != null);
      final page = ListView(
        key: ValueKey([_mobileSection, id, _selectedAlbumKey, activeArtist, _playlistFolderId].join('|')),
        padding: EdgeInsets.fromLTRB(mobile ? 18 : 24,
          collection ? (activeArtist != null && activeAlbumSongs == null ? 0 : 10)
            : mobile ? 6 : 24 + MediaQuery.paddingOf(context).top, mobile ? 18 : 30,
          28 + OrchidStyle.iosDockClearance(context) +
          (!_compact ? 104 : 0)),
        children: [
          widget.header,
          if (!showingPlaylists) ...[
            if (activeAlbumSongs != null &&
                (_albumView || _view == 'Artists' &&
                    activeArtist != null)) ...[
              _savedAlbumDetail(activeAlbumSongs),
            ] else if (_view == 'Artists' && activeArtist != null) ...[
              _savedArtistDetail(activeArtist, artistSongs, albums),
            ] else ...[
              if (!mobile) Text(widget.section == null ? 'Library' : _view, style: OrchidStyle.heading.copyWith(fontSize: 32)),
              const SizedBox(height: 8),
              if (_view != 'Downloaded') ...[
                Text(switch (_view) {
                    'Artists' => '${widget.library.savedArtists.length} followed artists',
                    'Albums' || 'Recently Added' => '${albums.length} saved albums',
                    _ => '${widget.library.librarySongs.length} saved songs',
                  }).small().muted(),
                const SizedBox(height: 18),
              ],
              _libraryTools(),
              const SizedBox(height: 18),
              if (_view == 'Downloaded')
                DownloadList(player: widget.player, query: _queryController.text)
              else if (_view == 'Artists')
                _savedArtistsGrid()
              else if (_albumView)
                _albumsGrid(albums)
              else
                _songList(widget.library.librarySongs),
            ],
          ] else if (selected) ...[
            if (!mobile && widget.playlistsOnly && widget.onPlaylistSelected != null)
              Align(alignment: Alignment.centerLeft,
                child: IconButton.ghost(
                  onPressed: () => widget.onPlaylistSelected!(null),
                  icon: const Icon(LucideIcons.arrowLeft))),
            LayoutBuilder(builder: (context, bounds) {
              final menu = OrchidHoverMenu(
                        showHoverButton: false,
                        openOnTap: true,
                        actions: [
                          if (id == 'favorites')
                            OrchidHoverAction('Play all favorites', LucideIcons.play,
                              () => _playCollection(widget.library.favorites)),
                          if (id == 'favorites')
                            OrchidHoverAction('Add favorites to queue', LucideIcons.listMusic,
                              () {
                                for (final song in widget.library.favorites) {
                                  widget.player.addToQueue(_track(song));
                                }
                              }),
                          if (activePlaylist != null) ...[
                          OrchidHoverAction('Create shared copy', LucideIcons.users,
                            () => _openSharedPlaylists(activePlaylist)),
                          OrchidHoverAction('Edit playlist', LucideIcons.pencil,
                            () => _editPlaylist(activePlaylist!)),
                          OrchidHoverAction(
                            widget.library.isPlaylistSaved(activePlaylist)
                              ? 'Remove from Library' : 'Add to Library',
                            LucideIcons.library,
                            () => widget.library.togglePlaylistSaved(activePlaylist!)),
                          OrchidHoverAction(
                            activePlaylist.pinned ? 'Unpin from Home' : 'Pin to Home',
                            LucideIcons.pin,
                            () => widget.library.setPlaylistPinned(
                              activePlaylist!, !activePlaylist.pinned)),
                          OrchidHoverAction('Delete playlist', LucideIcons.trash2,
                            () => _deletePlaylist(activePlaylist!)),
                          ],
                        ],
                        child: const BrowseGlass(child: SizedBox.square(dimension: 48,
                          child: Center(child: Icon(CupertinoIcons.ellipsis, size: 22)))),
                      );
              if (mobile) {
                return _mobileCollection(songs: selectedSongs, title: selectedTitle,
                  menu: menu, artwork: _playlistArtwork(selectedSongs, favorite: id == 'favorites'));
              }
              return OrchidDetailHeader(
                eyebrow: 'Playlist',
                title: selectedTitle,
                subtitle: '${selectedSongs.length} ${selectedSongs.length == 1 ? 'song' : 'songs'}',
                artwork: ClipRRect(borderRadius: BorderRadius.circular(12),
                  child: _playlistArtwork(selectedSongs, favorite: id == 'favorites')),
                actions: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  OrchidAdaptiveControls.button(
                    prominent: true,
                    onPressed: selectedSongs.isEmpty ? null : () => _playCollection(selectedSongs),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(LucideIcons.play, size: 17),
                      SizedBox(width: 7), Text('Play all')]),
                  ),
                  OrchidAdaptiveControls.button(
                    onPressed: selectedSongs.isEmpty ? null : () => _playCollection([...selectedSongs]..shuffle()),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(LucideIcons.shuffle, size: 17),
                      SizedBox(width: 7), Text('Shuffle')]),
                  ),
                  menu,
                ]),
              );
            }),
            const SizedBox(height: 18),
            _songList(selectedSongs, playlist: activePlaylist, playlistOrder: true),
          ] else ...[
            if (!mobile) Text('Playlists', style: OrchidStyle.heading.copyWith(fontSize: 32)),
            const SizedBox(height: 16),
            if (mobile && !widget.playlistsOnly)
              _mobilePlaylistsContent(playlists)
            else ...[
              _playlistsToolbar(),
              const SizedBox(height: 20),
              _playlistsGrid(playlists),
            ],
          ],
        ],
      );
      if (!mobile) return page;
      final sectionTitle = _playlistFolderId == null ? _mobileSection :
          widget.library.playlistFolders.where((folder)=>folder.id==_playlistFolderId)
            .map((folder)=>folder.name).firstOrNull ?? 'Folder';
      final navigation = MobileSectionNavigation(
        title:collection ? null : sectionTitle,
        trailing:collection ? null : _selectionAction(showingPlaylists,albums),
        accessory:!_mobileSelecting ? null : Padding(
          padding:const EdgeInsets.symmetric(horizontal:18),
          child:_mobileSelectionBar(albums)),
        child: page,
      );
      return collection ? AlbumPaper(
        artwork: activeAlbumSongs?.first.artwork ?? selectedSongs.firstOrNull?.artwork,
        child: navigation,
      ) : navigation;
    },
  );

}
