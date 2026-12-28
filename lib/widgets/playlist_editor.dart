import 'package:flutter/widgets.dart' as fw;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../services/music_library.dart';
import '../services/downloads.dart';
import 'download_status.dart';
import 'orchid_adaptive_controls.dart';
import 'grouped.dart';
import 'orchid_style.dart';
import 'playlist_artwork.dart';
import 'catalog_surfaces.dart';

typedef PlaylistDraft = ({String name, List<SavedSong> songs});

Future<T?> showPlaylistDialog<T>(BuildContext context, Widget child) =>
    fw.showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      pageBuilder: (context, _, __) => SafeArea(
        child: Padding(
          padding: MediaQuery.viewInsetsOf(context) + const EdgeInsets.all(12),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500, maxHeight: 620),
              child: MenuSurface(
                solid: true,
                radius: OrchidStyle.isPhonePlatform ? 30 : 16,
                child: Padding(padding: const EdgeInsets.all(16), child: child),
              ),
            ),
          ),
        ),
      ),
    );

Future<bool?> confirmPlaylistDeletion(BuildContext context, String name) =>
    showPlaylistDialog<bool>(
        context,
        Builder(
            builder: (context) => SingleChildScrollView(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Delete playlist?').large().semiBold(),
                        const SizedBox(height: 10),
                        Text(
                            '“$name” will be deleted. Its songs will stay in your library.'),
                        const SizedBox(height: 18),
                        Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              OrchidAdaptiveControls.button(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Cancel')),
                              const SizedBox(width: 8),
                              OrchidAdaptiveControls.button(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: Text('Delete', style: TextStyle(
                                      color: OrchidStyle.destructive(context)))),
                            ]),
                      ]),
                )));

Future<PlaylistDraft?> showPlaylistEditor(
        BuildContext context, MusicPlaylist playlist, List<SavedSong> library,
        {Downloads? downloads}) =>
    showPlaylistDialog<PlaylistDraft>(
        context, _PlaylistEditor(playlist, library, downloads));

class _PlaylistEditor extends StatefulWidget {
  final MusicPlaylist playlist;
  final List<SavedSong> library;
  final Downloads? downloads;
  const _PlaylistEditor(this.playlist, this.library, this.downloads);

  @override
  State<_PlaylistEditor> createState() => _PlaylistEditorState();
}

class _PlaylistEditorState extends State<_PlaylistEditor> {
  late final _name = TextEditingController(text: widget.playlist.name);
  late final _songs = [...widget.playlist.songs];
  final _search = TextEditingController();
  bool _adding = false;

  @override
  void dispose() {
    _name.dispose();
    _search.dispose();
    super.dispose();
  }

  Widget _row(SavedSong song) => Expanded(
          child: Row(children: [
        PlaylistThumbnail(song, size: 36, downloads: widget.downloads),
        const SizedBox(width: 10),
        Expanded(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text(song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 15.5)),
              Text(song.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.mutedForeground)),
            ])),
        if (widget.downloads != null) DownloadStatus(widget.downloads!, song),
      ]));

  Widget _libraryList() {
    final query = _search.text.trim().toLowerCase();
    final keys = _songs.map((song) => song.key).toSet();
    final matches = widget.library
        .where((song) =>
            !keys.contains(song.key) &&
            ('${song.title} ${song.artist} ${song.album ?? ''}')
                .toLowerCase()
                .contains(query))
        .toList();
    if (matches.isEmpty) {
      return Center(
          child: Text(query.isEmpty
                  ? 'No more songs to add from Library.'
                  : 'No matching songs.')
              .muted());
    }
    return ListView.builder(
      key: const ValueKey('library-picker'),
      itemCount: matches.length,
      itemBuilder: (context, index) {
        final song = matches[index];
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _songs.add(song)),
          child: SizedBox(
              height: 56,
              child: Row(children: [
                _row(song),
                Icon(CupertinoIcons.plus_circle_fill, size: 22,
                    color: Theme.of(context).colorScheme.primary),
              ])),
        );
      },
    );
  }

  Widget _trackList() {
    if (_songs.isEmpty) {
      return const SingleChildScrollView(
          child: LibraryEmptyState(
              title: 'No songs yet',
              hint: 'Add songs from your library, then drag to reorder them.'));
    }
    return fw.ReorderableList(
      itemCount: _songs.length,
      onReorderItem: (from, to) => setState(() {
        _songs.insert(to, _songs.removeAt(from));
      }),
      itemBuilder: (context, index) {
        final song = _songs[index];
        return SizedBox(
          key: ValueKey(song.key),
          height: 56,
          child: Row(children: [
            Semantics(
                label: 'Remove ${song.title}',
                child: IconButton.ghost(
                    onPressed: () => setState(() => _songs.removeAt(index)),
                    icon: Icon(CupertinoIcons.minus_circle_fill,
                        size: 21,
                        color: OrchidStyle.destructive(context)))),
            _row(song),
            fw.ReorderableDragStartListener(
                index: index,
                child: SizedBox.square(
                    dimension: 44,
                    child: Icon(CupertinoIcons.line_horizontal_3,
                        size: 19,
                        color: Theme.of(context).colorScheme.mutedForeground))),
          ]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Row(children: [
          OrchidAdaptiveControls.button(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          Expanded(
              child: Text(_adding ? 'Library' : 'Edit playlist',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 16))),
          OrchidAdaptiveControls.button(
              prominent: true,
              onPressed: _name.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(
                      context, (name: _name.text.trim(), songs: _songs)),
              child: const Text('Save')),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          if (!_adding) ...[
            SizedBox.square(
                dimension: 52,
                child: CatalogSleeve(
                    radius: 12,
                    child:
                        PlaylistArtwork(_songs, downloads: widget.downloads))),
            const SizedBox(width: 12),
          ],
          Expanded(
              child: TextField(
            key: ValueKey(_adding),
            controller: _adding ? _search : _name,
            placeholder: Text(_adding ? 'Search Library' : 'Playlist name'),
            onChanged: (_) => setState(() {}),
          )),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: Text(
                      '${_songs.length} ${_songs.length == 1 ? "song" : "songs"}')
                  .small()
                  .muted()),
          OrchidAdaptiveControls.button(
              onPressed: () => setState(() => _adding = !_adding),
              child: Text(_adding ? 'Back to playlist' : 'Add songs')),
        ]),
        const SizedBox(height: 7),
        Container(
            height: .7,
            color: Theme.of(context)
                .colorScheme
                .foreground
                .withValues(alpha: .14)),
        Expanded(child: _adding ? _libraryList() : _trackList()),
      ]);
}
