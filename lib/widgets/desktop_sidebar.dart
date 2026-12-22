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
  final VoidCallback onLibrary;
  final VoidCallback onReplay;
  final VoidCallback onRadio;
  final String? selectedPlaylistId;
  final ValueChanged<String?> onPlaylistSelected;
  final VoidCallback onSettings;
  final VoidCallback onProfile;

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
    required this.onLibrary,
    required this.onReplay,
    required this.onRadio,
    required this.selectedPlaylistId,
    required this.onPlaylistSelected,
    required this.onSettings,
    required this.onProfile,
  });

  Widget _nav(
      BuildContext context, String label, IconData icon, VoidCallback action,
      {bool selected = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: action,
        child: Container(
          height: 42,
          decoration: BoxDecoration(
            color: selected
                ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.14)
                : null,
            borderRadius: BorderRadius.circular(21),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Icon(icon,
                size: 19,
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.mutedForeground),
            const SizedBox(width: 12),
            Expanded(
                child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.foreground,
              ),
            )),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return OrchidGlassPanel(
      radius: 18,
      transparentOnDesktop: false,
      desktopLiquidGlass: true,
      child: SizedBox(
        width: 236,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
                child: ListView(padding: EdgeInsets.zero, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 14, 18),
                child: Row(children: [
                  Image.asset('assets/branding/orchid_icon.png',
                      width: 34, height: 34),
                  const SizedBox(width: 10),
                  const Text('Orchid',
                      style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.8)),
                ]),
              ),
              _nav(context, 'Home', LucideIcons.house, onHome,
                  selected: selectedTab == 0),
              _nav(context, 'Search', LucideIcons.search, onSearch,
                  selected: selectedTab == 1),
              _nav(context, 'New', LucideIcons.compass, onDiscover,
                  selected: selectedTab == 3),
              _nav(context, 'Radio', LucideIcons.radio, onRadio,
                  selected: selectedTab == 6),
              const SizedBox(height: 12),
              _nav(context, 'Library', LucideIcons.library, onLibrary,
                  selected: selectedTab == 2),
              _nav(context, 'Playlists', LucideIcons.listMusic, onPlaylists,
                  selected: selectedTab == 4 && selectedPlaylistId == null),
              _nav(context, 'Replay', LucideIcons.audioLines, onReplay,
                  selected: selectedTab == 5),
              const SizedBox(height: 17),
              const Padding(
                padding: EdgeInsets.fromLTRB(21, 0, 12, 9),
                child: Text('YOUR COLLECTION',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.3,
                        color: Color(0xFF88819D))),
              ),
              _nav(context, 'Favorites', LucideIcons.heart,
                  () => onPlaylistSelected('favorites'),
                  selected:
                      selectedTab == 4 && selectedPlaylistId == 'favorites'),
              ListenableBuilder(
                listenable: library,
                builder: (context, _) => Column(
                  children: [
                    for (final playlist in library.visiblePlaylists)
                      _nav(context, playlist.name, LucideIcons.listMusic,
                          () => onPlaylistSelected(playlist.id),
                          selected: selectedTab == 4 &&
                              selectedPlaylistId == playlist.id),
                    if (library.visiblePlaylists.isEmpty)
                      const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                        child: Text('Your playlists will appear here',
                            style: TextStyle(
                                fontSize: 11, color: Color(0xFF89819B))),
                      ),
                  ],
                ),
              ),
            ])),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 14),
              child: Row(children: [
                GestureDetector(
                    onTap: onProfile,
                    child: Container(
                      width: 38,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                            colors: [Color(0xFF8855C9), Color(0xFF522B96)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight),
                        shape: BoxShape.circle,
                      ),
                      child: avatarUrl == null
                          ? Text(
                              accountName.isNotEmpty
                                  ? accountName.characters.first.toUpperCase()
                                  : '?',
                              style: const TextStyle(
                                  color: OrchidStyle.musicText,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700))
                          : ClipOval(
                              child: Image.network(avatarUrl!,
                                  fit: BoxFit.cover,
                                  width: 38,
                                  height: 42,
                                  errorBuilder: (_, __, ___) => const Icon(
                                      LucideIcons.user,
                                      color: OrchidStyle.lilac))),
                    )),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    accountName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.foreground,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.ghost(
                  onPressed: onSettings,
                  icon: Icon(LucideIcons.settings,
                      size: 19,
                      color: Theme.of(context).colorScheme.mutedForeground),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
