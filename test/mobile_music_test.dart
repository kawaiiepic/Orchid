import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/widgets/mobile_section_navigation.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:orchid/screens/library_screen.dart';
import 'package:orchid/screens/settings_screen.dart';
import 'package:orchid/services/discord_presence.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/music_library.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/player_service.dart';
import 'package:orchid/widgets/mobile_catalog_header.dart';
import 'package:orchid/widgets/mobile_music_dock.dart';
import 'package:orchid/widgets/orchid_style.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('adding an album preserves track order without duplicate saves',
      () async {
    final library = MusicLibrary();
    addTearDown(library.dispose);
    const songs = [
      SavedSong('First', 'One', album: 'Album'),
      SavedSong('Second', 'One', album: 'Album'),
    ];
    await library.addAlbumToLibrary(songs);
    await library.addAlbumToLibrary(songs);
    expect(library.librarySongs, songs);
  });

  testWidgets('compact dock keeps search and navigation separate',
      (tester) async {
    int? selected;
    var expanded = false;
    Future<void> build(bool compact) async {
      await tester.pumpWidget(ShadcnApp(
          home: Center(
              child: SizedBox(
        width: 296,
        child: MobileMusicDock(
          page: 2,
          light: true,
          compact: compact,
          onSelect: (page) => selected = page,
          onCompactLeading: () => expanded = true,
          player: const Text('Playing'),
        ),
      ))));
      await tester.pump();
    }

    await build(false);
    expect(find.byType(glass.GlassTabBar), findsOneWidget);
    await tester.tap(find.text('Radio').hitTestable().first);
    expect(selected, 6);
    await build(true);
    expect(find.text('Playing'), findsOneWidget);
    expect(find.text('Radio'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Search'));
    expect(selected, 1);
    await tester.tap(find.bySemanticsLabel('Show navigation'));
    expect(expanded, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('album actions fit a small phone and play the selected album',
      (tester) async {
    var plays = 0;
    var shuffles = 0;
    var queued = 0;
    await tester.pumpWidget(ShadcnApp(
      home: Center(
          child: SizedBox(
              width: 284,
              child: MobileAlbumHeader(
                cover: const SizedBox.square(dimension: 216),
                title: 'A long album title that can wrap to two lines',
                artist: 'Artist',
                openArtist: () {},
                metadata: '12 tracks · 40 min',
                play: () => plays++,
                shuffle: () => shuffles++,
                enqueue: () => queued++,
              ))),
    ));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Shuffle album'));
    await tester.tap(find.text('Play'));
    await tester.tap(find.bySemanticsLabel('Add album to queue'));
    expect([plays, shuffles, queued], [1, 1, 1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'settings follows the edge drag, cancels, and returns one level at a time',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final account = OrchidAccount();
    final addons = AddonService();
    final player = PlayerService(addonService: addons);
    final discord = OrchidDiscordPresence(player);
    addTearDown(account.dispose);
    addTearDown(player.dispose);
    addTearDown(discord.dispose);
    await tester.pumpWidget(ShadcnApp(
        home: Builder(
            builder: (context) => Center(
                child: Button.ghost(
                    onPressed: () => pushMobileSection(
                        context,
                        (context) => SettingsScreen(
                            account: account,
                            addonService: addons,
                            discord: discord,
                            addons: const [],
                            onAddonsChanged: (_) {},
                            onBack: () => Navigator.of(context).maybePop())),
                    child: const Text('Open settings'))))));
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(find.byType(OrchidBackButton), findsOneWidget);
    await tester.tap(find.text('Sources'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsNothing);
    expect(find.byType(OrchidBackButton), findsOneWidget);
    final back = find.byType(OrchidBackButton);
    final before = tester.getTopLeft(back).dx;
    final drag = await tester.startGesture(const Offset(5, 180));
    await drag.moveBy(const Offset(30, 0));
    await tester.pump();
    await drag.moveBy(const Offset(92, 0));
    await tester.pump();
    expect(tester.getTopLeft(back.last).dx, greaterThan(before + 60));
    await tester.pump(const Duration(milliseconds: 250));
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(back).dx, closeTo(before, 1));
    expect(find.text('Settings'), findsNothing);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Open settings'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('library shows pinned playlists and distinct recent albums',
      (tester) async {
    final library = MusicLibrary();
    final player = PlayerService(addonService: AddonService());
    final account = OrchidAccount();
    addTearDown(library.dispose);
    addTearDown(player.dispose);
    addTearDown(account.dispose);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 812);
    library.playlists.addAll([
      MusicPlaylist(id: 'pinned', name: 'My mix', pinned: true),
      MusicPlaylist(id: 'normal', name: 'Not pinned'),
      MusicPlaylist(
          id: MusicLibrary.libraryPlaylistId,
          name: 'Library',
          songs: [
            const SavedSong('Song 1', 'One', album: 'First album'),
            const SavedSong('Song 2', 'One', album: 'First album'),
            const SavedSong('Single', 'Two'),
          ]),
    ]);
    final details = <bool>[];
    await tester.pumpWidget(ShadcnApp(
        home: OrchidMusicSurface(
            child: LibraryScreen(
      header: const SizedBox.shrink(),
      library: library,
      account: account,
      player: player,
      addonService: AddonService(),
      addons: const [],
      openExplore: () {},
      onDetailChanged: details.add,
    ))));
    await tester.pump();
    expect(find.text('My mix'), findsOneWidget);
    expect(find.text('Not pinned'), findsNothing);
    expect(find.text('First album'), findsOneWidget);
    expect(find.text('Single'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Playlists')).dy,
        lessThan(tester.getTopLeft(find.text('Artists')).dy));
    await tester.tap(find.text('My mix'));
    await tester.pumpAndSettle();
    expect(find.byType(MobileAlbumHeader), findsOneWidget);
    expect(details, [true]);
    expect(find.byType(OrchidBackButton), findsOneWidget);
    await tester.dragFrom(const Offset(8, 340), const Offset(310, 0));
    await tester.pumpAndSettle();
    expect(details, [true, false]);
    expect(find.text('My mix'), findsOneWidget);
    expect(find.byType(OrchidBackButton), findsNothing);
    await tester.tap(find.text('Songs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.text('Song 1'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(find.text('Add to queue'));
    await tester.pumpAndSettle();
    expect(player.queue.single.title, 'Song 1');
    expect(find.text('Select'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('My mix'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
