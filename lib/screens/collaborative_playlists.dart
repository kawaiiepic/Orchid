import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../services/collaborative_playlists.dart';
import '../services/music_library.dart';
import '../services/downloads.dart';
import '../widgets/download_status.dart';
import '../widgets/browse_spotlight.dart';
import '../widgets/catalog_surfaces.dart';
import '../widgets/mobile_catalog_header.dart';
import '../widgets/orchid_hover_menu.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../services/orchid_account.dart';
import '../widgets/orchid_adaptive_controls.dart';
import '../widgets/orchid_style.dart';
import '../widgets/mobile_section_navigation.dart';
import '../widgets/playlist_editor.dart';
import '../widgets/playlist_artwork.dart';

class CollaborativePlaylists extends StatefulWidget {
  final OrchidAccount account;
  final MusicLibrary library;
  final MusicPlaylist? source;
  final SharedPlaylist? detail;
  final Downloads? downloads;
  final void Function(List<SavedSong>, int) play;

  const CollaborativePlaylists({
    super.key,
    required this.account,
    required this.library,
    required this.play,
    this.source,
    this.detail,
    this.downloads,
  });

  @override
  State<CollaborativePlaylists> createState() => _CollaborativePlaylistsState();
}

class _CollaborativePlaylistsState extends State<CollaborativePlaylists> {
  late final _service = CollaborativePlaylistService(widget.account);
  late final _accountId = widget.account.email ?? widget.account.username;
  late final Timer _timer;
  List<SharedPlaylist> _items = [];
  String? _selected;
  String? _error;
  bool _saving = false;
  bool _loading = false;
  bool _loaded = false;
  int _request = 0;

  bool get _active =>
      mounted &&
      widget.account.signedIn &&
      _accountId == (widget.account.email ?? widget.account.username);

  @override
  void initState() {
    super.initState();
    widget.account.addListener(_accountChanged);
    final detail = widget.detail;
    if (detail == null) {
      _refresh();
    } else {
      _items = [detail];
      _loaded = true;
      _selected = detail.id;
    }
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ModalRoute.of(context)?.isCurrent == true &&
          TickerMode.valuesOf(context).enabled) {
        _refresh();
      }
    });
    if (widget.source != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_active) _edit(source: widget.source);
      });
    }
  }

  void _accountChanged() {
    if (!_active) {
      _request++;
      _items = [];
      _selected = null;
      _loading = false;
      _saving = false;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _timer.cancel();
    widget.account.removeListener(_accountChanged);
    super.dispose();
  }

  Future<void> _refresh({String? notice}) async {
    if (!_active || _loading || _saving) return;
    final request = ++_request;
    setState(() => _loading = true);
    try {
      final items = await _service.list();
      if (!_active || request != _request) return;
      setState(() {
        _items = items;
        _loaded = true;
        _error = notice;
        if (!_items.any((item) => item.id == _selected)) _selected = null;
      });
    } catch (error) {
      if (_active && request == _request) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (_active && request == _request) setState(() => _loading = false);
    }
  }

  Future<void> _write(Future<void> Function() action) async {
    if (!_active || _saving) return;
    // Ignore a refresh that started before the write.
    final request = ++_request;
    setState(() {
      _loading = false;
      _saving = true;
      _error = null;
    });
    String? conflict;
    try {
      await action();
    } on OrchidAuthException catch (error) {
      if (error.status == 409) {
        conflict =
            'Another member edited this playlist. Your changes were not saved. Review the latest version and edit again.';
      } else {
        if (_active && request == _request) _error = error.message;
      }
    } catch (error) {
      if (_active && request == _request) _error = error.toString();
    } finally {
      if (_active && request == _request) {
        setState(() => _saving = false);
        if (conflict != null || !_loaded) {
          await _refresh(notice: conflict ?? _error);
        }
      }
    }
  }

  Future<void> _showDetail(SharedPlaylist item) async {
    await pushMobileSection(
        context,
        (_) => MobileSectionNavigation(
            child: CollaborativePlaylists(
                account: widget.account,
                library: widget.library,
                downloads: widget.downloads,
                play: widget.play,
                detail: item)));
    if (_active) await _refresh();
  }

  void _open(SharedPlaylist item) {
    if (!_active) return;
    _items = [item, ..._items.where((other) => other.id != item.id)];
    if (widget.detail == null && OrchidStyle.iosDockClearance(context) > 0) {
      unawaited(_showDetail(item));
    } else {
      _selected = item.id;
    }
  }

  Future<void> _edit({SharedPlaylist? existing, MusicPlaylist? source}) async {
    final draft = await showPlaylistEditor(
        context,
        existing?.playlist ??
            source ??
            MusicPlaylist(id: '', name: 'New shared playlist'),
        widget.library.librarySongs,
        downloads: widget.downloads);
    if (!_active || draft == null) return;
    await _write(() async {
      _open(await _service.save(draft.name, draft.songs, existing: existing));
    });
  }

  Future<void> _join() async {
    var code = '';
    final value = await showPlaylistDialog<String>(
        context,
        Builder(
            builder: (context) => SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Join shared playlist').large().semiBold(),
                  const SizedBox(height: 12),
                  TextField(
                      placeholder: const Text('Invite code'),
                      onChanged: (value) => code = value.trim(),
                      onSubmitted: (value) {
                        if (value.trim().isNotEmpty) {
                          Navigator.pop(context, value.trim());
                        }
                      }),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, children: [
                    _button('Cancel', () => Navigator.pop(context)),
                    _button('Join', () {
                      if (code.isNotEmpty) Navigator.pop(context, code);
                    }, prominent: true),
                  ]),
                ]))));
    if (value != null && _active) {
      await _write(() async => _open(await _service.join(value)));
    }
  }

  Future<bool> _confirm(String title, String message, String action) async =>
      await showPlaylistDialog<bool>(
          context,
          Builder(
              builder: (context) => SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(title).large().semiBold(),
                    const SizedBox(height: 12),
                    Text(message),
                    const SizedBox(height: 16),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      _button('Cancel', () => Navigator.pop(context)),
                      _button(action, () => Navigator.pop(context, true),
                          prominent: true),
                    ]),
                  ])))) ??
      false;

  Future<void> _invite(SharedPlaylist item) async {
    if (!await _confirm(
        'Generate an invite code?',
        'Anyone with the code can join and edit “${item.playlist.name}”. Codes expire after seven days. A new code invalidates all previous codes.',
        'Generate')) {
      return;
    }
    await _write(() async {
      final code = await _service.invite(item);
      if (!_active) return;
      final copy = await _confirm('Invite code', code, 'Copy code');
      if (copy && _active) await Clipboard.setData(ClipboardData(text: code));
    });
  }

  Future<void> _leave(SharedPlaylist item) async {
    final action = item.owner ? 'Delete' : 'Leave';
    if (!await _confirm(
        '$action “${item.playlist.name}”?',
        item.owner
            ? 'This permanently deletes the shared playlist for every member.'
            : 'You will need an invite code to join again.',
        action)) {
      return;
    }
    await _write(() async {
      await _service.leave(item);
      if (!mounted || !_active) return;
      _items.removeWhere((other) => other.id == item.id);
      if (widget.detail != null && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
      _selected = null;
    });
  }

  Widget _button(String text, VoidCallback? action, {bool prominent = false}) =>
      OrchidAdaptiveControls.button(
          onPressed: action, prominent: prominent, child: Text(text));

  Widget _entry(SharedPlaylist item) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _saving
            ? null
            : () {
                if (OrchidStyle.iosDockClearance(context) > 0) {
                  _showDetail(item);
                } else {
                  setState(() => _selected = item.id);
                }
              },
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(children: [
              SizedBox.square(
                  dimension: 60,
                  child: CatalogSleeve(
                      radius: 12,
                      child: PlaylistArtwork(item.playlist.songs,
                          shared: true, downloads: widget.downloads))),
              const SizedBox(width: 14),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(item.playlist.name,
                            maxLines: 1, overflow: TextOverflow.ellipsis)
                        .semiBold(),
                    const SizedBox(height: 3),
                    Text(_details(item),
                        style: TextStyle(
                            fontSize: 14,
                            color:
                                Theme.of(context).colorScheme.mutedForeground)),
                  ])),
              const Icon(LucideIcons.chevronRight),
            ])),
      );

  String _details(SharedPlaylist item) {
    final count = item.playlist.songs.length;
    return '${item.owner ? "Owner" : "Member"} · ${item.members} ${item.members == 1 ? "member" : "members"} · $count ${count == 1 ? "song" : "songs"}';
  }

  Widget _header(SharedPlaylist? current) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (current != null && widget.detail == null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _saving ? null : () => setState(() => _selected = null),
              child: const SizedBox(
                  height: 44,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(LucideIcons.chevronLeft, size: 17),
                    SizedBox(width: 6),
                    Text('All shared playlists',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w500)),
                  ])),
            ),
          if (current == null) ...[
            Row(children: [
              Expanded(
                  child: Text('Shared playlists',
                      style: OrchidStyle.heading.copyWith(fontSize: 29))),
              CatalogGlassAction(CupertinoIcons.refresh, 'Refresh playlists',
                  _loading || _saving ? null : _refresh),
            ]),
            const SizedBox(height: 13),
            BrowseGlass(
                radius: 24,
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [
                            const SizedBox.square(
                                dimension: 46,
                                child: CatalogSleeve(
                                    radius: 13,
                                    child: PlaylistArtwork([], shared: true))),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Text(
                                    'Everyone can add, remove and reorder songs.',
                                    style: TextStyle(
                                        fontSize: 15,
                                        height: 1.3,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .foreground))),
                          ]),
                          const SizedBox(height: 16),
                          LayoutBuilder(builder: (_, bounds) {
                            final create = _button('New shared playlist',
                                _saving ? null : () => _edit(),
                                prominent: true);
                            final join = _button(
                                'Join with code', _saving ? null : _join);
                            if (bounds.maxWidth < 320) {
                              return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    create,
                                    const SizedBox(height: 9),
                                    join
                                  ]);
                            }
                            return Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [create, join]);
                          }),
                        ]))),
          ] else ...[
            const SizedBox(height: 8),
            Stack(alignment: Alignment.topRight, children: [
              Center(
                  child: SizedBox.square(
                      dimension: (MediaQuery.sizeOf(context).width * .50)
                          .clamp(128, 196),
                      child: CatalogSleeve(
                          elevated: true,
                          child: PlaylistArtwork(current.playlist.songs,
                              shared: true, downloads: widget.downloads)))),
              if (!_saving)
                OrchidHoverMenu(
                    showHoverButton: false,
                    openOnTap: true,
                    actions: [
                      OrchidHoverAction(
                          'Refresh playlists', LucideIcons.refreshCw, _refresh),
                      OrchidHoverAction(
                          current.owner ? 'Delete' : 'Leave',
                          current.owner
                              ? LucideIcons.trash2
                              : LucideIcons.logOut,
                          () => _leave(current)),
                    ],
                    child: Semantics(
                        button: true,
                        label: 'Playlist options',
                        child: const BrowseGlass(
                            child: SizedBox.square(
                                dimension: 46,
                                child: Center(
                                    child: Icon(CupertinoIcons.ellipsis,
                                        size: 21)))))),
            ]),
            const SizedBox(height: 18),
            Center(
                child: Text(current.playlist.name,
                    textAlign: TextAlign.center,
                    style: OrchidStyle.heading
                        .copyWith(fontSize: 27, letterSpacing: -.6))),
            const SizedBox(height: 6),
            Center(
                child: Text(_details(current),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 14,
                        color: Theme.of(context).colorScheme.mutedForeground))),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(
                  child: CatalogPlayButton(
                      play: current.playlist.songs.isEmpty
                          ? null
                          : () => widget.play(current.playlist.songs, 0))),
              const SizedBox(width: 8),
              _button('Edit playlist',
                  _saving ? null : () => _edit(existing: current)),
              if (current.owner) ...[
                const SizedBox(width: 8),
                CatalogGlassAction(CupertinoIcons.person_add, 'Invite',
                    _saving ? null : () => _invite(current)),
              ],
            ]),
          ],
          const SizedBox(height: 16),
          if (_error != null)
            Text(_error!,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.destructive)),
          if (_saving)
            const Text('Saving…').muted()
          else if (_loading && !_loaded)
            const Text('Loading playlists…').muted()
          else if (_loaded && _items.isEmpty)
            const LibraryEmptyState(
                title: 'No shared playlists yet',
                hint:
                    'Start a new playlist or ask a friend for an invite code.',
                icon: CupertinoIcons.person_2)
          else if (current != null && current.playlist.songs.isEmpty)
            const Text('Edit this playlist to add songs from your library.')
                .muted(),
        ],
      );

  @override
  Widget build(BuildContext context) {
    if (!_active) {
      return const Center(
          child: SingleChildScrollView(
              child: LibraryEmptyState(
                  title: 'Shared playlists',
                  hint: 'Sign in to use shared playlists.',
                  icon: CupertinoIcons.person_2)));
    }
    final current = _items.where((item) => item.id == _selected).firstOrNull;
    if (widget.detail != null && current == null) {
      return const Center(
          child: Text('This shared playlist is no longer available.'));
    }
    final songs = current?.playlist.songs;
    return OrchidMusicSurface(
        child: ListView.builder(
      key: ValueKey(_selected),
      padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          28 +
              (widget.detail == null
                  ? 0
                  : OrchidStyle.iosDockClearance(context))),
      itemCount: 1 + (songs?.length ?? _items.length),
      itemBuilder: (context, index) {
        if (index == 0) return _header(current);
        if (songs == null) return _entry(_items[index - 1]);
        final song = songs[index - 1];
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.play(songs, index - 1),
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(children: [
                PlaylistThumbnail(song, size: 44, downloads: widget.downloads),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(song.title,
                              maxLines: 1, overflow: TextOverflow.ellipsis)
                          .semiBold(),
                      const SizedBox(height: 2),
                      Text(song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              color: Theme.of(context)
                                  .colorScheme
                                  .mutedForeground)),
                    ])),
                if (widget.downloads != null)
                  DownloadStatus(widget.downloads!, song),
              ])),
        );
      },
    ));
  }
}
