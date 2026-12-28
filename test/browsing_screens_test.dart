import 'dart:convert';
import 'package:flutter/cupertino.dart'
    show CupertinoSearchTextField, CupertinoSliverRefreshControl;
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride, TargetPlatform;
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/app.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/screens/orchid_home_screen.dart';
import 'package:orchid/screens/discover_screen.dart';
import 'package:orchid/screens/search_screen.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/music_library.dart';
import 'package:orchid/services/downloads.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/player_service.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Downloads extends Downloads {
  bool availableOffline = true;
  @override
  bool contains(SavedSong song) =>
      availableOffline && song.title == 'Slow Down';
  void removeTestSong() {
    availableOffline = false;
    notifyListeners();
  }
}

class _Player extends PlayerService {
  _Player({required super.addonService});
  @override
  Future<void> playTrack(TrackResult track,
      {List<TrackResult>? fromQueue}) async {
    current = track;
    queue = fromQueue ?? [track];
  }
}

class _Account extends OrchidAccount {
  int homeCalls = 0;
  @override
  bool get signedIn => true;
  @override
  Future<Map<String, dynamic>> orchidHome() async {
    homeCalls++;
    return {
      'charts': _songs,
      'featuredAlbums': _songs,
      'recent': [_songs.first],
    };
  }

  @override
  Future<Map<String, dynamic>> dailyMixes() async => {
        'mixes': [
          for (final song in _songs.take(2))
            {
              'tracks': [song]
            },
          {'tracks': []}
        ]
      };
  @override
  Future<Map<String, dynamic>> replay(
          {required int year, required int month}) async =>
      {};
  @override
  Future<Map<String, dynamic>> searchAppleCatalog(String query) async => {
        'playlists': [
          {'id': 'mix', 'name': 'Night songs'}
        ],
      };
  @override
  Future<Map<String, dynamic>> applePlaylist(String id) async =>
      {'tracks': _songs};
}

final _songs = [
  for (final (i, name) in [
    'Late Night',
    'Slow Down',
    'Paper Wings',
    'Moonrise',
    'The Other Side of Town',
    'Breathe'
  ].indexed)
    {
      'name': name,
      'title': name,
      'artist': [
        'Bella',
        'Mateo',
        'Moonbeam',
        'The Stars',
        'Willow',
        'Juno'
      ][i],
      'image': 'https://example.org/$i.jpg'
    },
];
const _out = String.fromEnvironment('ORCHID_BROWSE_SNAPSHOTS');

void main() {
  setUpAll(() async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final entry in manifest.where((e) =>
        e['family'].contains('GeistSans') ||
        e['family'].contains('LucideIcons') ||
        e['family'].contains('CupertinoIcons'))) {
      final loader = FontLoader(entry['family']);
      for (final font in entry['fonts']) {
        loader.addFont(rootBundle.load(font['asset']));
      }
      await loader.load();
      // Linux widget tests lack the iOS system font. Reuse a bundled face
      // for Cupertino text so screenshots remain readable in CI.
      if (entry['family'].contains('GeistSans')) {
        final fallback = FontLoader('CupertinoSystemText');
        for (final font in entry['fonts']) {
          fallback.addFont(rootBundle.load(font['asset']));
        }
        await fallback.load();
      }
    }
  });

  for (final width in [320.0, 390.0, 393.0, 1120.0]) {
    final ios = width == 393 || width == 320;
    testWidgets('music shelves and search fit a $width viewport',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'orchid_recent_searches_v1': ['Moonbeam', 'Slow Down']
      });
      debugDefaultTargetPlatformOverride = width > 850
          ? TargetPlatform.linux
          : ios
              ? TargetPlatform.iOS
              : TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, width == 320 ? 568 : 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      tester.platformDispatcher.platformBrightnessTestValue =
          width > 850 || width == 320 ? Brightness.light : Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      if (_out.isNotEmpty) {
        // Optional local sample covers keep the screenshot pass network-free.
        await tester.runAsync(() async {
          for (final (index, song) in _songs.indexed) {
            final file = File('$_out/art/$index.jpg');
            if (!file.existsSync()) continue;
            final bytes = await file.readAsBytes();
            final decoded = await decodeImageFromList(bytes);
            final provider = NetworkImage(song['image']!);
            imageCache.putIfAbsent(
                provider,
                () => OneFrameImageStreamCompleter(
                    Future.value(ImageInfo(image: decoded))));
          }
        });
      }
      final account = _Account()..username = 'Sam';
      final library = MusicLibrary()
        ..playlists.add(MusicPlaylist(id: 'one', name: 'Evening drive', songs: [
          const SavedSong('Late Night', 'Bella',
              artwork: 'https://example.org/0.jpg')
        ]));
      final downloads = _Downloads();
      final addons = AddonService(downloads: downloads);
      final player = _Player(addonService: addons);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      addTearDown(player.dispose);
      final boundary = GlobalKey();
      Future<void> snapshot(String label) async {
        expect(tester.takeException(), isNull);
        if (_out.isNotEmpty) {
          await tester.runAsync(() async {
            final render = boundary.currentContext!.findRenderObject()
                as RenderRepaintBoundary;
            final image = await render.toImage();
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            await File('$_out/${label}_$width.png')
                .writeAsBytes(data!.buffer.asUint8List());
            image.dispose();
          });
        }
      }

      Future<void> show(String label, Widget page) async {
        await tester.pumpWidget(OrchidApp(
            home:
                RepaintBoundary(key: boundary, child: Scaffold(child: page))));
        await tester.pumpAndSettle();
        await snapshot(label);
      }

      await show(
          'home',
          OrchidHomeScreen(
              header: const Padding(
                  padding: EdgeInsets.only(bottom: 14),
                  child: Text('Home',
                      style: TextStyle(
                          fontSize: 32, fontWeight: FontWeight.w700))),
              player: player,
              library: library,
              addonService: addons,
              addons: const [],
              account: account,
              openExplore: () {},
              openPlaylist: (_) {},
              scrollController: scroll,
              openReplay: () {},
              openRadio: () {},
              openTopSongs: () {},
              openMixBuilder: () {},
              openProfile: () {}));
      expect(find.text('Favorites Mix'), findsOneWidget);
      expect(find.text('Something different'), findsNothing);
      // Lower shelves are built lazily, so bring each one into range.
      Future<void> reveal(Finder target) async {
        while (target.evaluate().isEmpty &&
            scroll.offset < scroll.position.maxScrollExtent) {
          scroll.jumpTo((scroll.offset + 200)
              .clamp(0.0, scroll.position.maxScrollExtent));
          await tester.pumpAndSettle();
        }
        expect(target, findsOneWidget);
      }

      await reveal(find.text('Your listening, looked back on'));
      await reveal(find.byIcon(LucideIcons.circleArrowDown));
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      if (ios) {
        expect(find.byType(CupertinoSliverRefreshControl, skipOffstage: false),
            findsOneWidget);
        final homeCalls = account.homeCalls;
        await tester.dragFrom(const Offset(180, 90), const Offset(0, 340));
        await tester.pumpAndSettle();
        expect(account.homeCalls, homeCalls + 1);
      }
      await show(
          'discover',
          DiscoverScreen(
              header: const SizedBox.shrink(),
              account: account,
              player: player,
              addonService: addons,
              addons: const [],
              library: library));
      expect(find.text('FEATURED ALBUM'), findsWidgets);
      final calls = account.homeCalls;
      expect(find.byIcon(LucideIcons.circleArrowDown), findsOneWidget);
      if (ios) {
        await tester.dragFrom(const Offset(180, 90), const Offset(0, 340));
      } else {
        await tester.tap(find.byIcon(LucideIcons.refreshCw));
      }
      await tester.pumpAndSettle();
      expect(account.homeCalls, calls + 1);
      await tester.tap(find.text('Slow Down').last);
      expect(player.current?.title, 'Slow Down');
      expect(player.queue.length, _songs.length);
      await show(
          'search',
          SearchScreen(
              header: const SizedBox.shrink(),
              account: account,
              player: player,
              addonService: addons,
              addons: const [],
              library: library));
      expect(find.text('Moonbeam'), findsOneWidget);
      expect(find.text('Browse Categories'), findsOneWidget);
      if (ios) {
        expect(find.byType(CupertinoSearchTextField), findsOneWidget);
        // The scope appears once the field is active, as in Music.
        await tester.tap(find.byType(EditableText));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Your Library').first);
        await tester.pumpAndSettle();
        expect(find.text('Search Your Library'), findsOneWidget);
        await snapshot('library-search');
        await tester.tap(find.text('Catalog').first);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText), 'cancel me');
        await tester.pump();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('cancel me'), findsNothing);
        expect(find.text('Browse Categories'), findsOneWidget);
      }
      await tester.enterText(find.byType(EditableText), 'night');
      await tester.pump();
      if (find.text('Playlists').evaluate().isEmpty) {
        await tester.drag(find.text('Top Results'), const Offset(-240, 0));
        await tester.pumpAndSettle();
      }
      if (find.text('Playlists').evaluate().isEmpty) {
        await tester.drag(find.text('Songs').first, const Offset(-240, 0));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text('Playlists').first);
      await tester.pump();
      await tester.tap(find.text('Playlists').first);
      await tester.pumpAndSettle();
      await snapshot('playlist-results');
      await tester.tap(find.text('Night songs'));
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.circleArrowDown), findsOneWidget);
      downloads.removeTestSong();
      await tester.pump();
      expect(find.byIcon(LucideIcons.circleArrowDown), findsNothing);
      if (width == 320) {
        await tester.dragFrom(const Offset(170, 438), const Offset(0, -290));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text('Paper Wings'));
      await tester.pump();
      await tester.tap(find.text('Paper Wings'));
      expect(player.current?.title, 'Paper Wings');
      expect(player.queue.length, _songs.length);
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
