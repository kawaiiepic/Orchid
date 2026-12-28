import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/app.dart';
import 'package:orchid/screens/library_screen.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/music_library.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/player_service.dart';
import 'package:orchid/widgets/desktop_sidebar.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('sidebar sections switch the library and leave open albums',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1200, 800);
    addTearDown(t.view.reset);
    final addons = AddonService();
    final player = PlayerService(addonService: addons);
    final account = OrchidAccount();
    addTearDown(player.dispose);
    addTearDown(account.dispose);
    final library = MusicLibrary()
      ..playlists.add(MusicPlaylist(
          id: MusicLibrary.libraryPlaylistId,
          name: 'Library',
          songs: [const SavedSong('Moonrise', 'The Stars', album: 'Tides')]));
    var section = 'Songs';
    var request = 0;
    await t.pumpWidget(OrchidApp(
      home: Scaffold(
        child: StatefulBuilder(
          builder: (context, setState) => Row(children: [
            DesktopSidebar(
              selectedTab: 2,
              library: library,
              accountName: 'Sam',
              onHome: () {},
              onSearch: () {},
              onDiscover: () {},
              onPlaylists: () {},
              librarySection: section,
              onLibrarySection: (value) => setState(() {
                section = value;
                request++;
              }),
              onReplay: () {},
              onRadio: () {},
              selectedPlaylistId: null,
              onPlaylistSelected: (_) {},
              onSettings: () {},
            ),
            Expanded(
              child: LibraryScreen(
                header: const SizedBox.shrink(),
                library: library,
                account: account,
                player: player,
                addonService: addons,
                addons: const [],
                openExplore: () {},
                section: section,
                sectionRequest: request,
                onSectionChanged: (value) => setState(() {
                  section = value;
                  request++;
                }),
              ),
            ),
          ]),
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('1 saved songs'), findsOneWidget);

    final albums = find.descendant(
        of: find.byType(DesktopSidebar), matching: find.text('Albums'));
    await t.tap(albums);
    await t.pumpAndSettle();
    expect(find.text('1 saved albums'), findsOneWidget);

    await t.tap(find.text('Tides'));
    await t.pumpAndSettle();
    expect(find.text('1 saved albums'), findsNothing);

    // Choosing the section that is already open returns to its grid.
    await t.tap(albums);
    await t.pumpAndSettle();
    expect(find.text('1 saved albums'), findsOneWidget);

    // The buttons above the library stay in step with the sidebar.
    await t.tap(find.descendant(
        of: find.byType(LibraryScreen), matching: find.text('Songs')));
    await t.pumpAndSettle();
    expect(section, 'Songs');
    expect(find.text('1 saved songs'), findsOneWidget);

    await t.tap(find.descendant(
        of: find.byType(DesktopSidebar),
        matching: find.text('Recently Added')));
    await t.pumpAndSettle();
    expect(find.text('Tides'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
