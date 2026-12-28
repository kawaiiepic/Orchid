import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../services/downloads.dart';
import '../services/music_library.dart';
import 'orchid_style.dart';
import 'playlist_artwork.dart';

/// Desktop-only navigation surface. The active tab is owned by ShellScreen.
class DesktopSidebar extends StatelessWidget {
  final int selectedTab;
  final MusicLibrary library;
  final String accountName;
  final String? avatarUrl;
  final VoidCallback onHome;
  final VoidCallback onSearch;
  final VoidCallback onDiscover;
  final VoidCallback onPlaylists;
  final String librarySection;
  final ValueChanged<String> onLibrarySection;
  final VoidCallback onReplay;
  final VoidCallback onRadio;
  final String? selectedPlaylistId;
  final ValueChanged<String?> onPlaylistSelected;
  final VoidCallback onSettings;
  final Downloads? downloads;

  static const width = 228.0;

  const DesktopSidebar({
    super.key,
    required this.selectedTab,
    required this.library,
    required this.accountName,
    this.avatarUrl,
    required this.onHome,
    required this.onSearch,
    required this.onDiscover,
    required this.onPlaylists,
    required this.librarySection,
    required this.onLibrarySection,
    required this.onReplay,
    required this.onRadio,
    required this.selectedPlaylistId,
    required this.onPlaylistSelected,
    required this.onSettings,
    this.downloads,
  });

  static const _sections = [
    ('Recently Added', CupertinoIcons.clock),
    ('Artists', CupertinoIcons.music_mic),
    ('Albums', CupertinoIcons.square_stack),
    ('Songs', CupertinoIcons.music_note),
    ('Downloaded', CupertinoIcons.arrow_down_circle),
  ];

  Widget _heading(BuildContext context, String label) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 12, 5),
        child: Text(label,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.mutedForeground)),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final paper = OrchidStyle.isPaper(context);
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: paper ? const Color(0xFFF0EFEE) : const Color(0xFF29292C),
        border: Border(
            right: BorderSide(
                color: scheme.foreground.withValues(alpha: .09), width: .7)),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListenableBuilder(
                listenable: library,
                builder: (context, _) => ListView(
                  padding: const EdgeInsets.only(top: 18, bottom: 12),
                  children: [
                    _SidebarItem('Search', CupertinoIcons.search, onSearch,
                        selected: selectedTab == 1),
                    _SidebarItem('Home', CupertinoIcons.house, onHome,
                        selected: selectedTab == 0),
                    _SidebarItem(
                        'New', CupertinoIcons.square_grid_2x2, onDiscover,
                        selected: selectedTab == 3),
                    _SidebarItem('Radio',
                        CupertinoIcons.dot_radiowaves_left_right, onRadio,
                        selected: selectedTab == 6),
                    _heading(context, 'Library'),
                    if (library.visiblePlaylists.any((p) => p.pinned))
                      _SidebarGroup('Pins', CupertinoIcons.pin, [
                        for (final playlist
                            in library.visiblePlaylists.where((p) => p.pinned))
                          _playlist(playlist, indent: true),
                      ]),
                    for (final (label, icon) in _sections)
                      _SidebarItem(label, icon, () => onLibrarySection(label),
                          selected:
                              selectedTab == 2 && librarySection == label),
                    _SidebarItem('Replay',
                        CupertinoIcons.arrow_counterclockwise, onReplay,
                        selected: selectedTab == 5),
                    _heading(context, 'Playlists'),
                    _SidebarItem('All Playlists',
                        CupertinoIcons.square_grid_3x2, onPlaylists,
                        selected:
                            selectedTab == 4 && selectedPlaylistId == null),
                    _SidebarItem('Favorite Songs', CupertinoIcons.star_fill,
                        () => onPlaylistSelected('favorites'),
                        boxed: true,
                        selected: selectedTab == 4 &&
                            selectedPlaylistId == 'favorites'),
                    for (final folder in library.playlistFolders)
                      _SidebarGroup(
                          folder.name,
                          CupertinoIcons.folder,
                          [
                            for (final playlist in library.visiblePlaylists
                                .where((p) => p.folderId == folder.id))
                              _playlist(playlist, indent: true),
                          ],
                          key: ValueKey(folder.id)),
                    for (final playlist in library.visiblePlaylists)
                      if (!library.playlistFolders
                          .any((folder) => folder.id == playlist.folderId))
                        _playlist(playlist),
                    if (library.visiblePlaylists.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 8),
                        child: Text('Your playlists will appear here',
                            style: TextStyle(
                                fontSize: 12, color: scheme.mutedForeground)),
                      ),
                  ],
                ),
              ),
            ),
            Container(
                height: .7, color: scheme.foreground.withValues(alpha: .09)),
            Padding(
              padding: const EdgeInsets.fromLTRB(9, 8, 9, 10),
              child: Semantics(
                button: true,
                label: 'Account settings',
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onSettings,
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      decoration: BoxDecoration(
                        color: selectedTab == 9
                            ? scheme.foreground.withValues(alpha: .10)
                            : null,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(children: [
                        ClipOval(
                          child: SizedBox.square(
                            dimension: 28,
                            child: avatarUrl == null
                                ? _initial(scheme)
                                : Image.network(avatarUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) =>
                                        _initial(scheme)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(accountName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 14, color: scheme.foreground)),
                        ),
                        Icon(CupertinoIcons.gear,
                            size: 19, color: scheme.mutedForeground),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _playlist(MusicPlaylist playlist, {bool indent = false}) =>
      _SidebarItem(playlist.name, CupertinoIcons.music_note_list,
          () => onPlaylistSelected(playlist.id),
          indent: indent,
          leading: PlaylistArtwork(playlist.songs, downloads: downloads),
          selected: selectedTab == 4 && selectedPlaylistId == playlist.id);

  Widget _initial(ColorScheme scheme) => ColoredBox(
        color: scheme.mutedForeground.withValues(alpha: .35),
        child: Center(
          child: Text(
              accountName.isEmpty
                  ? '?'
                  : accountName.characters.first.toUpperCase(),
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: scheme.foreground)),
        ),
      );
}

/// A collapsible sidebar entry: Pins and playlist folders.
class _SidebarGroup extends StatefulWidget {
  const _SidebarGroup(this.label, this.icon, this.children, {super.key});
  final String label;
  final IconData icon;
  final List<Widget> children;

  @override
  State<_SidebarGroup> createState() => _SidebarGroupState();
}

class _SidebarGroupState extends State<_SidebarGroup> {
  bool _open = true;

  @override
  Widget build(BuildContext context) => Column(children: [
        _SidebarItem(
            widget.label, widget.icon, () => setState(() => _open = !_open),
            expanded: _open),
        if (_open) ...widget.children,
      ]);
}

class _SidebarItem extends StatefulWidget {
  const _SidebarItem(this.label, this.icon, this.onTap,
      {this.selected = false,
      this.leading,
      this.indent = false,
      this.boxed = false,
      this.expanded});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;

  /// Artwork shown instead of the icon.
  final Widget? leading;
  final bool indent;

  /// Draws the icon inside a rounded outline.
  final bool boxed;

  /// Non-null for a group; whether its children are showing.
  final bool? expanded;

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: widget.selected,
      expanded: widget.expanded,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: 33,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            padding: EdgeInsets.only(left: widget.indent ? 18 : 0, right: 9),
            decoration: BoxDecoration(
              color: scheme.foreground.withValues(
                  alpha: widget.selected
                      ? .10
                      : _hovered
                          ? .05
                          : 0),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              SizedBox(
                  width: 17,
                  child: widget.expanded == null
                      ? null
                      : Icon(
                          widget.expanded!
                              ? CupertinoIcons.chevron_down
                              : CupertinoIcons.chevron_forward,
                          size: 11,
                          color: scheme.mutedForeground)),
              SizedBox(width: 23, child: Center(child: _leading(scheme))),
              const SizedBox(width: 8),
              Expanded(
                child: Text(widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14.5,
                        fontWeight:
                            widget.selected ? FontWeight.w700 : FontWeight.w400,
                        color: scheme.foreground)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _leading(ColorScheme scheme) {
    if (widget.leading != null) {
      return SizedBox.square(
          dimension: 22,
          child: ClipRRect(
              borderRadius: BorderRadius.circular(4), child: widget.leading));
    }
    if (!widget.boxed) {
      return Icon(widget.icon, size: 18.5, color: scheme.primary);
    }
    return Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
            border: Border.all(color: scheme.primary, width: 1.4),
            borderRadius: BorderRadius.circular(4)),
        child: Icon(widget.icon, size: 10, color: scheme.primary));
  }
}
