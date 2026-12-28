import '../widgets/download_list.dart';
import '../widgets/browse_spotlight.dart';
import '../widgets/catalog_surfaces.dart';
import '../widgets/download_status.dart';
import 'dart:async';
import 'package:flutter/widgets.dart' as fw;
import '../services/spotify_service.dart';
import '../services/youtube_playlist.dart';
import '../widgets/shell_scope.dart';
import '../widgets/glass_pill.dart';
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
      return GlassPill(children: [
        GlassPillButton(CupertinoIcons.plus, 'Create playlist or folder', _showMobilePlaylistAddMenu),
        OrchidHoverMenu(
          showHoverButton: false, openOnTap: true,
          actions: [
            OrchidHoverAction(_mobilePlaylistListMode ? 'View as Grid' : 'View as List',
              _mobilePlaylistListMode ? CupertinoIcons.square_grid_2x2 : CupertinoIcons.list_bullet,
              () => setState(() => _mobilePlaylistListMode = !_mobilePlaylistListMode)),
            for (final sort in _playlistSorts)
              OrchidHoverAction('Sort by $sort', sort == _playlistSort
                  ? CupertinoIcons.check_mark : CupertinoIcons.arrow_up_arrow_down,
                () => setState(() => _playlistSort = sort)),
          ],
          child: const GlassPillButton(CupertinoIcons.ellipsis, 'Playlist options', null)),
      ]);
    }
    final hasItems = switch (_view) {
      'Artists' => widget.library.savedArtists.isNotEmpty || widget.library.librarySongs.isNotEmpty,
      'Albums' => albums.isNotEmpty,
      'Songs' => widget.library.librarySongs.isNotEmpty,
      _ => false,
    };
    if (!hasItems && !_mobileSelecting) return null;
    final select = OrchidAdaptiveControls.button(
      onPressed:()=>setState((){
        _mobileSelecting = !_mobileSelecting;
        _mobileSelected.clear();
      }),
      child:Text(_mobileSelecting ? 'Cancel' : 'Select'),
    );
    if (_view != 'Artists') return select;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      select, const SizedBox(width: 8),
      OrchidHoverMenu(
        showHoverButton: false, openOnTap: true, actions: [_followingAction],
        child: const GlassPill(children: [
          GlassPillButton(CupertinoIcons.ellipsis, 'Artist options', null)])),
    ]);
  }

  static const _playlistSorts = ['Recents', 'Recently Added', 'Alphabetical', 'Creator', 'Custom Order'];

  OrchidHoverAction get _followingAction => OrchidHoverAction(
    _followingOnly ? 'Show all artists' : 'Following only',
    _followingOnly ? CupertinoIcons.person_2 : CupertinoIcons.star,
    () => setState(() => _followingOnly = !_followingOnly));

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
    final playlists = widget.library.visiblePlaylists;
    const entries = [
      (title: 'Playlists', icon: CupertinoIcons.music_note_list),
      (title: 'Artists', icon: CupertinoIcons.music_mic),
      (title: 'Albums', icon: CupertinoIcons.square_stack),
      (title: 'Songs', icon: CupertinoIcons.music_note),
      (title: 'Downloaded', icon: CupertinoIcons.arrow_down_circle),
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
    return ListView(
      padding: EdgeInsets.fromLTRB(16,
        6 + MediaQuery.paddingOf(context).top, 16,
        OrchidStyle.iosDockClearance(context) + 20),
      children: [
        RootHeader('Library', actions: [
          GlassPill(children: [
            GlassPillButton(CupertinoIcons.text_badge_plus, 'New playlist', _newPlaylist),
            GlassPillButton(CupertinoIcons.ellipsis, 'Library options', _showMobilePlaylistAddMenu),
          ]),
        ]),
        const SizedBox(height: 14),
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
        for (final entry in entries)
          Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openMobileSection(entry.title),
              child: Row(children: [
                SizedBox(width: 27, child: Icon(entry.icon, size: 23,
                  color: Theme.of(context).colorScheme.foreground)),
                const SizedBox(width: 14),
                Expanded(child: Container(
                  height: 52,
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(
                    color: Theme.of(context).colorScheme.foreground.withValues(alpha: .13),
                    width: .6))),
                  child: Row(children: [
                    Expanded(child: Text(entry.title, style: TextStyle(
                      fontSize: 19, letterSpacing: -.3,
                      color: Theme.of(context).colorScheme.foreground,
                    ))),
                    Icon(CupertinoIcons.chevron_forward, size: 17,
                      color: Theme.of(context).colorScheme.mutedForeground.withValues(alpha: .6)),
                  ]),
                )),
              ]),
            ),
          ),
        const SizedBox(height: 28),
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

  Widget _landingGrid(int columns, List<Widget> tiles) => LayoutBuilder(
    builder: (context, bounds) {
      final spacing = columns == 2 ? 14.0 : 12.0;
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
            radius: artwork is ClipOval ? 100 : 8, child: artwork,
          )),
          const SizedBox(height: 6),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: centered ? 14 : 15, fontWeight: FontWeight.w400,
              color: Theme.of(context).colorScheme.foreground)),
          if (subtitle != null)
            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.mutedForeground)),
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
    const menuWidth = 262.0;
    final right = 18.0;
    final actions = <OrchidHoverAction>[
      OrchidHoverAction('Create New Playlist', CupertinoIcons.text_badge_plus, _newPlaylist),
      OrchidHoverAction('Create New Folder', CupertinoIcons.folder_badge_plus, _newFolder),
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
          top: top.clamp(8.0, screen.height - 240.0).toDouble(),
          right: right,
          width: menuWidth,
          child: OrchidGlassPanel(
            radius: 24,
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
                          color: Theme.of(context).colorScheme.foreground),
                        const SizedBox(width: 12),
                        Expanded(child: Text(action.label,
                          style: TextStyle(
                            fontSize: 16.5,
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

  bool _mobilePlaylistListMode = true;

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
      Center(child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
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

  /// Column titles above a desktop song table.
  Widget _songTableHeader() {
    final scheme = Theme.of(context).colorScheme;
    Widget label(String text, [TextAlign align = TextAlign.start]) => Text(text,
      textAlign: align, maxLines: 1, style: TextStyle(fontSize: 12.5,
        fontWeight: FontWeight.w500, color: scheme.mutedForeground));
    return Container(
      height: 30,
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(
        color: scheme.foreground.withValues(alpha: .12), width: .7))),
      child: _songColumns(title: label('Title'), time: label('Time', TextAlign.end),
        artist: label('Artist'), album: label('Album')),
    );
  }

  Widget _songColumns({required Widget title, required Widget time,
      required Widget artist, required Widget album}) => LayoutBuilder(
    builder: (context, box) => Row(children: [
      const SizedBox(width: 10),
      Expanded(flex: 6, child: title),
      const SizedBox(width: 12),
      SizedBox(width: 46, child: time),
      const SizedBox(width: 24),
      Expanded(flex: 4, child: artist),
      if (box.maxWidth >= 600) ...[
        const SizedBox(width: 12),
        Expanded(flex: 4, child: album),
      ],
      const SizedBox(width: 40),
    ]));

  Widget _songRow(SavedSong song, int number, {MusicPlaylist? playlist,
      List<SavedSong>? collection, bool album = false}) {
    final mobile = _compact;
    final numbered = album || (mobile && _selectedAlbumKey != null);
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 14, color: scheme.mutedForeground);
    final selecting = mobile && _mobileSelecting && _mobileSection == 'Songs';
    Widget text(String value, TextStyle style) => Text(value,
      maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    DownloadCover cover(double size) => DownloadCover(widget.addonService.downloads,
      song, size: size, radius: size > 40 ? 6 : 4,
      fallback: AppleCover(artist: song.artist, name: song.title,
        album: song.album, fallbackUrl: song.artwork,
        placeholder: sleeveFallback(song.artist, song.title, song.album),
        size: size, radius: size > 40 ? 6 : 4));
    final duration = trackDurationLabel(song.duration) ?? '—';
    final Widget content;
    if (!mobile && !numbered) {
      content = Container(
        height: 38,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(6),
          color: scheme.foreground.withValues(alpha: number.isOdd ? .045 : 0)),
        child: _songColumns(
          title: Row(children: [
            cover(28), const SizedBox(width: 10),
            Expanded(child: text(song.title, const TextStyle(fontSize: 14.5))),
            DownloadStatus(widget.addonService.downloads, song),
          ]),
          time: Text(duration, textAlign: TextAlign.end, style: muted),
          artist: text(song.artist, const TextStyle(fontSize: 14.5)),
          album: text(song.album?.isNotEmpty == true ? song.album! : 'Unknown album',
            const TextStyle(fontSize: 14.5))),
      );
    } else {
      content = Row(children: [
        if (numbered || selecting) ...[
          SizedBox(width: 28, child: Center(child: selecting
            ? _selectionMark(_songSelectionKey(song))
            : Text('$number', style: muted.copyWith(fontSize: 15)))),
          const SizedBox(width: 8),
        ],
        if (!numbered) ...[cover(48), const SizedBox(width: 12)],
        Expanded(child: Container(
          constraints: BoxConstraints(minHeight: numbered ? 48 : 60),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(
            color: scheme.foreground.withValues(alpha: .11), width: .6))),
          child: Row(children: [
            Expanded(child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                text(song.title, TextStyle(fontSize: mobile ? 17 : 15)),
                if (!numbered) text(song.artist, muted.copyWith(fontSize: 14.5)),
              ],
            )),
            DownloadStatus(widget.addonService.downloads, song),
            if (!mobile) Text(duration, style: muted),
            if (!_mobileSelecting) const SizedBox(width: 40),
          ]),
        )),
      ]);
    }
    return OrchidHoverSurface(
      child: SongContextMenu(
        showMenuButton: !_mobileSelecting,
        track: _track(song), player: widget.player,
        library: widget.library, addonService: widget.addonService,
        addons: widget.addons, playlist: playlist,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (selecting) {
              _toggleMobileSelection(_songSelectionKey(song));
              return;
            }
            widget.player.setAddons(widget.addons);
            widget.player.playTrack(_track(song),
              fromQueue: collection?.map(_track).toList()).catchError((Object e) {
              debugPrint('[Orchid Library] Playback failed: $e');
            });
          },
          child: content,
        ),
      ),
    );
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
          if (!_compact) _songTableHeader(),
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
        if (!_compact) _songTableHeader(),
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
        CupertinoSearchTextField(
          backgroundColor: Theme.of(context).colorScheme.foreground.withValues(alpha: .08),
          controller:_queryController,focusNode:_librarySearchFocus,
          placeholder: switch (_compact ? _mobileSection : null) {
            final section? => 'Search $section',
            _ => 'Search your library',
          },
          style:DefaultTextStyle.of(context).style.copyWith(fontSize:17,color:Theme.of(context).colorScheme.foreground),
          placeholderStyle:DefaultTextStyle.of(context).style.copyWith(fontSize:17,color:Theme.of(context).colorScheme.mutedForeground),
          padding:const EdgeInsets.symmetric(vertical:11,horizontal:6),
          borderRadius:BorderRadius.circular(22),
          onChanged:(_)=>setState((){}),
        )
      else OrchidGlassPanel(
        radius: 18,
        transparentOnDesktop: false,
        child: SizedBox(
          height: _compact ? 46 : 34,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: _compact ? 16 : 12),
            child: Row(children: [
              Icon(CupertinoIcons.search,
                size: 17, color: Theme.of(context).colorScheme.mutedForeground),
              const SizedBox(width: 8),
              Expanded(
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _queryController,
                  builder: (context, value, _) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      if (value.text.isEmpty)
                        IgnorePointer(
                          child: Text(_compact ? 'Search your library…' : 'Find in ${widget.section ?? _view}',
                            style: TextStyle(
                              fontSize: 15,
                              color: Theme.of(context).colorScheme.mutedForeground,
                            ),
                          ),
                        ),
                      fw.EditableText(
                        controller: _queryController,
                        focusNode: _librarySearchFocus,
                        style: DefaultTextStyle.of(context).style.copyWith(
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
      if (!_compact && widget.section == null) ...[
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final view in [
            'Songs', 'Albums', 'Artists', 'Downloaded'])
            OrchidAdaptiveControls.button(
              prominent: _view == view,
              onPressed: () {
                setState(() => _view = view);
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
      actions: _playlistActions(playlist, action),
      child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: action,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: OrchidHoverZoom(
                child: _playlistArtwork(songs, favorite: favorite))),
          ),
          const SizedBox(height: 8),
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14.5)),
          Text('${songs.length} ${songs.length == 1 ? 'song' : 'songs'}', maxLines: 1,
            overflow: TextOverflow.ellipsis).small().muted(),
        ]),
      ),
    ),
  );

  List<OrchidHoverAction> _playlistActions(MusicPlaylist? playlist, VoidCallback open) => [
        OrchidHoverAction('Open playlist', LucideIcons.listMusic, open),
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
      ];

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
      const gap = 16.0;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: entries.length,
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 206,
          crossAxisSpacing: gap,
          mainAxisSpacing: 16,
          childAspectRatio: .79,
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
                        borderRadius: BorderRadius.circular(8),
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
                  Text(song.album!, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15)),
                  Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14.5,
                      color: Theme.of(context).colorScheme.mutedForeground)),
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
      metadata: _songTotal(songs),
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

  String _songTotal(List<SavedSong> songs) {
    final seconds = songs.fold<int>(0, (sum, song) => sum + (song.duration ?? 0));
    final minutes = (seconds / 60).round();
    return '${songs.length} ${songs.length == 1 ? 'song' : 'songs'}'
        '${minutes == 0 ? '' : ', $minutes ${minutes == 1 ? 'minute' : 'minutes'}'}';
  }

  /// Shuffle, Play and a menu beneath a desktop album or playlist title.
  Widget _collectionActions(List<SavedSong> songs, Widget menu) => Row(
    mainAxisSize: MainAxisSize.min, children: [
      CatalogGlassAction(CupertinoIcons.shuffle, 'Shuffle', songs.isEmpty ? null
        : () => _playCollection([...songs]..shuffle()), size: 34),
      const SizedBox(width: 10),
      CatalogPlayButton(play: songs.isEmpty ? null : () => _playCollection(songs)),
      const SizedBox(width: 10),
      menu,
    ]);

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
            child: CatalogGlassAction(CupertinoIcons.chevron_back, 'Back',
              () => setState(() => _selectedAlbumKey = null), size: 36)),
        const SizedBox(height: 8),
        OrchidDetailHeader(
          title: album.album!,
          subtitle: album.artist,
          onSubtitle: () => openArtistPage(context,
            artist: album.artist, account: widget.account, player: widget.player,
            addonService: widget.addonService, addons: widget.addons, library: widget.library),
          eyebrow: _songTotal(songs),
          artwork: DownloadCover(widget.addonService.downloads, album, size: 270, radius: 0,
            fallback: AppleCover(artist: album.artist, name: album.album!,
              isAlbum: true, fallbackUrl: album.artwork,
              placeholder: sleeveFallback(album.artist, album.title, album.album),
              size: 270, radius: 0)),
          actions: _collectionActions(songs, OrchidHoverMenu(
            showHoverButton: false, openOnTap: true,
            actions: [
              OrchidHoverAction('Add album to queue', LucideIcons.listPlus, () {
                for (final song in songs) {
                  widget.player.addToQueue(_track(song));
                }
              }),
              OrchidHoverAction('View full album', CupertinoIcons.square_stack,
                () => openAlbumPage(context, artist: album.artist, album: album.album!,
                  artwork: album.artwork, player: widget.player,
                  addonService: widget.addonService, addons: widget.addons,
                  library: widget.library)),
            ],
            child: const CatalogGlassAction(CupertinoIcons.ellipsis, 'More options', null,
              size: 34, passive: true))),
        ),
        const SizedBox(height: 28),
        for (var i = 0; i < songs.length; i++) _songRow(songs[i], i + 1, album: true),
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
            artist: artist, fallbackUrl: art, size: 132, radius: 66);
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(artist, style: const TextStyle(fontSize: 30,
                fontWeight: FontWeight.w700, letterSpacing: -.6)),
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
                    Icon(CupertinoIcons.play_fill, size: 15),
                    SizedBox(width: 6), Text('Play'),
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
        else ...[
          if (!_compact) _songTableHeader(),
          for (var i = 0; i < songs.length; i++)
            _songRow(songs[i], i + 1),
        ],
      ],
    );
  }

  List<String> _artistNames() {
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
    return allArtists.values
        .where((name) => name.toLowerCase().contains(query)).toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  /// Circular portraits with names. Desktop keeps this list beside the
  /// chosen artist's albums and songs.
  Widget _artistRows(List<String> artists, {String? selected}) {
    final scheme = Theme.of(context).colorScheme;
    if (artists.isEmpty) {
      return LibraryEmptyState(title: _followingOnly ? 'No followed artists' : 'No artists found',
        hint: 'Follow artists or save their music to see them here.',
        icon: CupertinoIcons.person_2);
    }
    final mobile = _compact;
    return Column(children: [
      for (final artist in artists)
        OrchidHoverMenu(
          showHoverButton: false,
          actions: [OrchidHoverAction(
            widget.library.isArtistSaved(artist)
                ? 'Unfollow artist' : 'Follow artist',
            CupertinoIcons.star,
            () => widget.library.toggleArtistSaved(artist))],
          child: Semantics(button: true, selected: !mobile && artist == selected,
            child: MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (mobile && _mobileSelecting && _mobileSection == 'Artists') {
                _toggleMobileSelection(artist);
              } else if (mobile) {
                _openMobileSection('Artists', artist: artist);
              } else {
                setState(() {
                  _selectedArtist = artist;
                  _selectedAlbumKey = null;
                });
                widget.onDetailChanged?.call(true);
              }
            },
            child: Container(
              padding: mobile ? EdgeInsets.zero
                  : const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(8),
                color: !mobile && artist == selected
                    ? scheme.foreground.withValues(alpha: .09) : null),
              child: Row(children: [
                if (_mobileSelecting && _mobileSection == 'Artists') ...[
                  _selectionMark(artist), const SizedBox(width: 12)],
                ClipOval(child: ArtistArtwork(artist: artist,
                  fallbackUrl: widget.library.savedArtists[artist],
                  size: mobile ? 48 : 36, radius: 24)),
                const SizedBox(width: 13),
                Expanded(child: Container(
                  height: mobile ? 62 : 48,
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(
                    color: scheme.foreground.withValues(alpha:
                      !mobile && artist == selected ? 0 : .11), width: .6))),
                  child: Row(children: [
                    Expanded(child: Text(artist, maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: mobile ? 18 : 14.5))),
                    if (widget.library.isArtistSaved(artist))
                      const Icon(CupertinoIcons.star_fill, size: 11,
                        color: OrchidStyle.star, semanticLabel: 'Following'),
                    if (mobile) ...[
                      const SizedBox(width: 8),
                      Icon(CupertinoIcons.chevron_forward, size: 16,
                        color: scheme.mutedForeground.withValues(alpha: .6)),
                    ],
                  ]),
                )),
              ]),
            ),
          ))),
        ),
    ]);
  }

  Widget _artistsSplit(Map<String, List<SavedSong>> albums, String? chosen,
      List<SavedSong>? album) {
    final artists = _artistNames();
    final artist = chosen ?? artists.firstOrNull;
    final songs = artist == null ? <SavedSong>[] : widget.library.librarySongs
        .where((song) => song.artist.trim().toLowerCase() ==
            artist.trim().toLowerCase()).toList();
    final top = 22 + MediaQuery.paddingOf(context).top;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        width: 248,
        decoration: BoxDecoration(border: Border(right: BorderSide(width: .7,
          color: Theme.of(context).colorScheme.foreground.withValues(alpha: .1)))),
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, top, 12, 104),
          children: [
            Row(children: [
              Expanded(child: Text('Artists', style: OrchidStyle.heading.copyWith(fontSize: 32))),
              OrchidHoverMenu(showHoverButton: false, openOnTap: true,
                actions: [_followingAction],
                child: const CatalogGlassAction(CupertinoIcons.ellipsis,
                  'Artist options', null, size: 32, passive: true)),
            ]),
            const SizedBox(height: 12),
            _libraryTools(),
            const SizedBox(height: 12),
            _artistRows(artists, selected: artist),
            const SizedBox(height: 14),
            _countLabel('${widget.library.savedArtists.length} followed artists'),
          ],
        ),
      ),
      Expanded(child: artist == null ? const SizedBox.shrink() : ListView(
        key: ValueKey('$artist|$_selectedAlbumKey'),
        padding: EdgeInsets.fromLTRB(26, top, 28, 132),
        children: [
          if (album != null) _savedAlbumDetail(album)
          else _savedArtistDetail(artist, songs, albums),
        ],
      )),
    ]);
  }

  Widget _countLabel(String text) => Center(child: Text(text, style: TextStyle(
    fontSize: 13, color: Theme.of(context).colorScheme.mutedForeground)));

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

  List<OrchidHoverAction> _folderActions(PlaylistFolder folder) => [
        OrchidHoverAction('Open folder', LucideIcons.folderOpen,
          () => _openFolder(folder.id)),
        OrchidHoverAction('Rename folder', LucideIcons.pencil, () async {
          final name = await _askName('Rename ${folder.name}');
          if (name != null) await widget.library.renamePlaylistFolder(folder, name);
        }),
        OrchidHoverAction('Delete folder', LucideIcons.trash2,
          () => widget.library.deletePlaylistFolder(folder), destructive: true),
      ];

  /// The first playlists inside a folder, small on a neutral tile.
  Widget _folderArtwork(PlaylistFolder folder) {
    final inside = widget.library.visiblePlaylists
        .where((p) => p.folderId == folder.id).take(4).toList();
    return ColoredBox(
      color: Theme.of(context).colorScheme.foreground.withValues(alpha: .08),
      child: LayoutBuilder(builder: (context, box) {
        final side = box.maxWidth;
        if (inside.isEmpty) {
          return Center(child: Icon(CupertinoIcons.folder, size: side * .42,
            color: Theme.of(context).colorScheme.mutedForeground));
        }
        return Padding(padding: EdgeInsets.all(side * .1), child: Wrap(
          spacing: side * .06, runSpacing: side * .06, children: [
            for (final playlist in inside) SizedBox.square(dimension: side * .36,
              child: ClipRRect(borderRadius: BorderRadius.circular(side * .035),
                child: _playlistArtwork(playlist.songs))),
          ]));
      }),
    );
  }

  Widget _playlistFolderCard(PlaylistFolder folder, int count) =>
    OrchidHoverMenu(
      showHoverButton: false,
      actions: _folderActions(folder),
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
                  borderRadius: BorderRadius.circular(8),
                  child: _folderArtwork(folder)),
              ),
              const SizedBox(height: 8),
              Text(folder.name, maxLines: 1,
                overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5)),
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
          if (_playlistFolderId == null) SizedBox(
            width: tileWidth, height: tileWidth + 50,
            child: _playlistButton('Favorite Songs', widget.library.favorites,
              () => widget.onPlaylistSelected?.call('favorites'), favorite: true)),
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

  /// List row used on phones: artwork, title and creator over a hairline.
  Widget _playlistRow(String title, String subtitle, Widget artwork,
      VoidCallback open, {List<OrchidHoverAction> actions = const []}) {
    final scheme = Theme.of(context).colorScheme;
    return OrchidHoverMenu(showHoverButton: false, actions: actions,
      child: Semantics(button: true, child: GestureDetector(
        behavior: HitTestBehavior.opaque, onTap: open,
        child: Row(children: [
          Padding(padding: const EdgeInsets.symmetric(vertical: 7),
            child: SizedBox.square(dimension: 66,
              child: CatalogSleeve(radius: 6, child: artwork))),
          const SizedBox(width: 14),
          Expanded(child: Container(height: 80,
            decoration: BoxDecoration(border: Border(bottom: BorderSide(
              color: scheme.foreground.withValues(alpha: .12), width: .6))),
            child: Row(children: [
              Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 18, letterSpacing: -.25)),
                  if (subtitle.isNotEmpty) Text(subtitle, maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, color: scheme.mutedForeground)),
                ])),
              Icon(CupertinoIcons.chevron_forward, size: 17,
                color: scheme.mutedForeground.withValues(alpha: .6)),
            ]))),
        ]))));
  }

  Widget _mobilePlaylistsContent(List<MusicPlaylist> playlists) {
    final query = _queryController.text.trim().toLowerCase();
    bool matches(String name) => name.toLowerCase().contains(query);
    final root = _playlistFolderId == null;
    final sorted = _sortedPlaylists(playlists).where((p) => matches(p.name)).toList();
    final folders = !root ? const <PlaylistFolder>[]
        : widget.library.playlistFolders.where((f) => matches(f.name)).toList();
    int inside(PlaylistFolder folder) =>
        playlists.where((playlist) => playlist.folderId == folder.id).length;
    final empty = sorted.isEmpty && folders.isEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _libraryTools(),
      const SizedBox(height: 14),
      if (root && matches('Favorite Songs'))
        _playlistRow('Favorite Songs', '', _playlistArtwork(widget.library.favorites, favorite: true),
          () => _selectMobilePlaylist('favorites')),
      if (root && matches('Shared playlists'))
        _playlistRow('Shared playlists', 'Made with friends',
          const PlaylistArtwork([], shared: true), _openSharedPlaylists),
      if (empty && query.isEmpty) LibraryEmptyState(
        title: root ? 'No playlists yet' : 'This folder is empty',
        hint: 'Collect songs for any mood or moment.', action: 'New playlist', onTap: _newPlaylist),
      if (_mobilePlaylistListMode) ...[
        for (final folder in folders)
          _playlistRow(folder.name,
            '${inside(folder)} ${inside(folder) == 1 ? 'Playlist' : 'Playlists'}',
            _folderArtwork(folder), () => _openFolder(folder.id),
            actions: _folderActions(folder)),
        for (final playlist in sorted)
          _playlistRow(playlist.name,
            playlist.creator == 'You' ? widget.account.username ?? 'You' : playlist.creator,
            _playlistArtwork(playlist.songs), () => _selectMobilePlaylist(playlist.id),
            actions: _playlistActions(playlist, () => _selectMobilePlaylist(playlist.id))),
      ] else if (!empty) ...[
        const SizedBox(height: 18),
        LayoutBuilder(builder: (context, bounds) {
          const spacing = 14.0;
          final width = (bounds.maxWidth - spacing) / 2;
          return Wrap(spacing: spacing, runSpacing: 20, children: [
            for (final folder in folders) SizedBox(width: width, height: width + 48,
              child: _playlistFolderCard(folder, inside(folder))),
            for (final playlist in sorted) SizedBox(width: width, height: width + 48,
              child: _playlistButton(playlist.name, playlist.songs,
                () => _selectMobilePlaylist(playlist.id), playlist: playlist)),
          ]);
        }),
      ],
    ]);
  }

  Widget _playlistsToolbar() {
    final folder = widget.library.playlistFolders
        .where((f) => f.id == _playlistFolderId).firstOrNull;
    return Row(children: [
      if (_playlistFolderId != null)
        IconButton.ghost(
          onPressed: () => setState(() => _playlistFolderId = null),
          icon: const Icon(CupertinoIcons.chevron_back, size: 20,
            semanticLabel: 'All playlists')),
      Expanded(child: Text(folder?.name ?? 'Playlists', maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: OrchidStyle.heading.copyWith(fontSize: 32))),
      if (_playlistSort == 'Custom Order') ...[
        OrchidAdaptiveControls.button(
          prominent: _reorderingPlaylists,
          onPressed: () => setState(() =>
            _reorderingPlaylists = !_reorderingPlaylists),
          child: Text(_reorderingPlaylists ? 'Done' : 'Reorder'),
        ),
        const SizedBox(width: 8),
      ],
      OrchidHoverMenu(
        showHoverButton: false, openOnTap: true,
        actions: [
          for (final sort in _playlistSorts)
            OrchidHoverAction(sort, sort == _playlistSort
                ? CupertinoIcons.check_mark : LucideIcons.arrowDownUp,
              () => setState(() {
                _playlistSort = sort;
                _reorderingPlaylists = false;
              })),
        ],
        child: _playlistToolbarChip(LucideIcons.arrowDownUp, _playlistSort),
      ),
      const SizedBox(width: 8),
      OrchidHoverMenu(
        showHoverButton: false, openOnTap: true,
        actions: [
          for (final size in const ['S', 'M', 'L', 'XL'])
            OrchidHoverAction(size, size == _playlistSize
                ? CupertinoIcons.check_mark : LucideIcons.layoutGrid,
              () => setState(() => _playlistSize = size)),
        ],
        child: _playlistToolbarChip(LucideIcons.layoutGrid,
          'Size: $_playlistSize'),
      ),
      const SizedBox(width: 8),
      CatalogGlassAction(CupertinoIcons.person_2, 'Shared playlists',
        _openSharedPlaylists, size: 34),
      const SizedBox(width: 8),
      if (_importingPlaylist != null) ...[
        Text('Importing $_importingPlaylist…').small().muted(),
        const SizedBox(width: 8),
      ],
      OrchidHoverMenu(
        showHoverButton: false, openOnTap: true,
        actions: [
          OrchidHoverAction('New playlist', CupertinoIcons.text_badge_plus, _newPlaylist),
          if (_playlistFolderId == null)
            OrchidHoverAction('New folder', CupertinoIcons.folder_badge_plus, _newFolder),
          if (_importingPlaylist == null) ...[
            OrchidHoverAction('Import Spotify playlist', LucideIcons.download, _spotifyImport),
            OrchidHoverAction('Import YouTube playlist', LucideIcons.listVideo, _youtubeImport),
          ],
        ],
        child: const CatalogGlassAction(CupertinoIcons.plus, 'Create or import playlists',
          null, size: 34, passive: true)),
    ]);
  }

  Widget _playlistToolbarChip(IconData icon, String label) =>
    Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(17),
        color: Theme.of(context).colorScheme.muted,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: Theme.of(context).colorScheme.foreground),
        const SizedBox(width: 6), Text(label, style: const TextStyle(fontSize: 13.5)),
        const SizedBox(width: 4), Icon(LucideIcons.chevronDown, size: 13,
          color: Theme.of(context).colorScheme.mutedForeground),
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
      if (!mobile && !showingPlaylists && _view == 'Artists') {
        return _artistsSplit(albums, activeArtist, activeAlbumSongs);
      }
      final collection = mobile && (selected || activeAlbumSongs != null || activeArtist != null);
      final page = ListView(
        key: ValueKey([_mobileSection, id, _selectedAlbumKey, activeArtist, _playlistFolderId].join('|')),
        padding: EdgeInsets.fromLTRB(mobile ? 16 : 28,
          collection ? (activeArtist != null && activeAlbumSongs == null ? 0 : 10)
            : mobile ? 6 : 22 + MediaQuery.paddingOf(context).top, mobile ? 16 : 28,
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
              if (mobile) ...[
                Text(_mobileSection ?? _view, style: OrchidStyle.heading),
                const SizedBox(height: 12),
                _libraryTools(),
                const SizedBox(height: 14),
              ] else ...[
                Row(children: [
                  Expanded(child: Text(widget.section == null ? 'Library' : _view,
                    style: OrchidStyle.heading.copyWith(fontSize: 32))),
                  if (widget.section != null) SizedBox(width: 230, child: _libraryTools()),
                ]),
                if (widget.section == null) ...[
                  const SizedBox(height: 14), _libraryTools()],
                const SizedBox(height: 18),
              ],
              if (_view == 'Downloaded')
                DownloadList(player: widget.player, query: _queryController.text)
              else if (_view == 'Artists')
                _artistRows(_artistNames())
              else if (_albumView)
                _albumsGrid(albums)
              else
                _songList(widget.library.librarySongs),
              if (_view != 'Downloaded') ...[
                const SizedBox(height: 18),
                _countLabel(switch (_view) {
                  'Artists' => '${widget.library.savedArtists.length} followed artists',
                  'Albums' || 'Recently Added' => '${albums.length} saved albums',
                  _ => '${widget.library.librarySongs.length} saved songs',
                }),
              ],
            ],
          ] else if (selected) ...[
            if (!mobile && widget.playlistsOnly && widget.onPlaylistSelected != null)
              Align(alignment: Alignment.centerLeft,
                child: Padding(padding: const EdgeInsets.only(bottom: 14),
                  child: CatalogGlassAction(CupertinoIcons.chevron_back, 'Back',
                    () => widget.onPlaylistSelected!(null), size: 36))),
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
                            () => _deletePlaylist(activePlaylist!), destructive: true),
                          ],
                        ],
                        child: CatalogGlassAction(CupertinoIcons.ellipsis, 'More options', null,
                          size: mobile ? 50 : 34, passive: true),
                      );
              if (mobile) {
                return _mobileCollection(songs: selectedSongs, title: selectedTitle,
                  menu: menu, artwork: _playlistArtwork(selectedSongs, favorite: id == 'favorites'));
              }
              return OrchidDetailHeader(
                eyebrow: _songTotal(selectedSongs),
                title: selectedTitle,
                subtitle: activePlaylist == null || activePlaylist.creator == 'You'
                    ? widget.account.username ?? 'You' : activePlaylist.creator,
                accentSubtitle: true,
                artwork: _playlistArtwork(selectedSongs, favorite: id == 'favorites'),
                actions: _collectionActions(selectedSongs, menu),
              );
            }),
            const SizedBox(height: 18),
            _songList(selectedSongs, playlist: activePlaylist, playlistOrder: true),
          ] else ...[
            if (mobile) ...[
              Text(_playlistFolderId == null ? 'Playlists'
                : widget.library.playlistFolders.where((f) => f.id == _playlistFolderId)
                    .map((f) => f.name).firstOrNull ?? 'Folder', style: OrchidStyle.heading),
              const SizedBox(height: 12),
            ],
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
      final navigation = MobileSectionNavigation(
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
