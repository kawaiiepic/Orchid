import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../services/music_library.dart';
import 'orchid_style.dart';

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
    return OrchidGlassPanel(
      radius: 20,
      transparentOnDesktop: false,
      desktopLiquidGlass: true,
      child: SizedBox(
        width: 236,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 16, bottom: 12),
                children: [
                  _SidebarItem('Search', CupertinoIcons.search, onSearch,
                      selected: selectedTab == 1),
                  _SidebarItem('Home', CupertinoIcons.house, onHome,
                      selected: selectedTab == 0),
                  _SidebarItem(
                      'New', CupertinoIcons.square_grid_2x2, onDiscover,
                      selected: selectedTab == 3),
                  _SidebarItem(
                      'Radio',
                      CupertinoIcons.dot_radiowaves_left_right,
                      onRadio,
                      selected: selectedTab == 6),
                  _heading(context, 'Library'),
                  for (final (label, icon) in _sections)
                    _SidebarItem(label, icon, () => onLibrarySection(label),
                        selected: selectedTab == 2 && librarySection == label),
                  _SidebarItem('Replay', CupertinoIcons.arrow_counterclockwise, onReplay,
                      selected: selectedTab == 5),
                  _heading(context, 'Playlists'),
                  _SidebarItem('All Playlists',
                      CupertinoIcons.square_grid_3x2, onPlaylists,
                      tinted: false,
                      selected: selectedTab == 4 && selectedPlaylistId == null),
                  _SidebarItem('Favorite Songs', CupertinoIcons.star,
                      () => onPlaylistSelected('favorites'),
                      selected: selectedTab == 4 &&
                          selectedPlaylistId == 'favorites'),
                  ListenableBuilder(
                    listenable: library,
                    builder: (context, _) => Column(children: [
                      for (final playlist in library.visiblePlaylists)
                        _SidebarItem(
                            playlist.name,
                            CupertinoIcons.music_note_list,
                            () => onPlaylistSelected(playlist.id),
                            tinted: false,
                            selected: selectedTab == 4 &&
                                selectedPlaylistId == playlist.id),
                      if (library.visiblePlaylists.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 8),
                          child: Text('Your playlists will appear here',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.mutedForeground)),
                        ),
                    ]),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(9, 4, 9, 10),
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

class _SidebarItem extends StatefulWidget {
  const _SidebarItem(this.label, this.icon, this.onTap,
      {this.selected = false, this.tinted = true});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;
  final bool tinted;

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
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: 34,
            margin: const EdgeInsets.symmetric(horizontal: 9, vertical: 1),
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: scheme.foreground.withValues(
                  alpha: widget.selected
                      ? .12
                      : _hovered
                          ? .05
                          : 0),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(children: [
              SizedBox(
                  width: 22,
                  child: Icon(widget.icon,
                      size: 18,
                      color: widget.tinted
                          ? scheme.primary
                          : scheme.mutedForeground)),
              const SizedBox(width: 9),
              Expanded(
                child: Text(widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: widget.selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: scheme.foreground)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
