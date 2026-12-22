import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/home_recommendations.dart';
import 'package:orchid/services/music_library.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/player_service.dart';
import 'package:orchid/widgets/recommendation_shelf.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Catalog extends OrchidAccount {
  final calls = <String>[];

  @override
  Future<Map<String, dynamic>> searchAppleCatalog(String query) async {
    calls.add(query);
    return {
      'tracks': [
        {
          'artist': query,
          'title': 'New release',
          'image': 'https://example.org/1'
        },
        {'artist': 'Wrong artist', 'title': 'Bad match'},
      ],
    };
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('recent plays outweigh older ones and favorites influence discovery',
      () {
    final library = MusicLibrary()..savedArtists['Favorite'] = null;
    final profile = HomeRecommendations(library, {
      'recent': [
        {'title': 'Played', 'artist': 'Today'},
        {'title': 'Played', 'artist': 'Yesterday'},
      ]
    });
    expect(profile.seeds, ['Favorite', 'Today']);
    final picks = profile.rank(
      charts: const [
        SavedSong('Old', 'Yesterday'),
        SavedSong('Fresh', 'Today'),
        SavedSong('Loved', 'Favorite'),
        SavedSong(' PLAYED ', 'today'),
      ],
      mixes: [],
      catalog: [],
      hidden: {},
    );
    expect(picks.map((pick) => pick.song.title), ['Loved', 'Fresh', 'Old']);
    expect(picks.first.reason, 'From a favorite artist');
  });

  test('one artist per pass, hidden and repeated songs are excluded', () {
    final library = MusicLibrary()
      ..favorites.add(const SavedSong('Never forget', 'Artist'))
      ..recentlyPlayed.add(const SavedSong('On repeat', 'Artist'));
    final picks = HomeRecommendations(library, null).rank(
      charts: const [SavedSong('Other', 'New name'), SavedSong('A', 'ARTIST')],
      mixes: const [
        SavedSong('A', 'Artist'),
        SavedSong('B', 'Artist'),
        SavedSong('C', 'Artist')
      ],
      catalog: const [
        SavedSong('On repeat', 'Artist'),
        SavedSong('Hidden', 'New name')
      ],
      hidden: {'new name|hidden'},
    );
    expect(picks.map((pick) => pick.song.title), ['A', 'Other', 'B']);
  });

  test('cold start uses charts and unavailable catalog falls back to library',
      () {
    final library = MusicLibrary();
    final charts = homeSongs([
      null,
      {'artist': '', 'title': 'X'},
      {'artist': 'A', 'title': '東京'}
    ]);
    final cold = HomeRecommendations(library, null)
        .rank(charts: charts, mixes: [], catalog: [], hidden: {});
    expect(cold.single.reason, 'On the charts');
    library.favorites.add(const SavedSong('Memory', 'Artist'));
    final offline = HomeRecommendations(library, null)
        .rank(charts: [], mixes: [], catalog: [], hidden: {});
    expect(offline.single.reason, 'Rediscover from your library');
  });

  testWidgets(
      'Home fetches matching artists once, hides picks and supports undo',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(340, 650);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final library = MusicLibrary()..savedArtists['Artist'] = null;
    final account = _Catalog();
    final addons = AddonService();
    final player = PlayerService(addonService: addons);
    addTearDown(player.dispose);
    await tester.pumpWidget(ShadcnApp(
        home: RecommendationShelf(
      account: account,
      listener: 'listener',
      library: library,
      player: player,
      addonService: addons,
      addons: const [],
      history: null,
      mixes: const [],
      loading: false,
    )));
    await tester.pumpAndSettle();
    expect(find.text('New release'), findsOneWidget);
    expect(find.text('Bad match'), findsNothing);
    await tester
        .tap(find.bySemanticsLabel('Hide New release from recommendations'));
    await tester.pumpAndSettle();
    expect(find.text('New release'), findsNothing);
    expect(await HiddenPicks('listener').load(), {'artist|new release'});
    expect(await HiddenPicks('other').load(), isEmpty);
    tester.view.physicalSize = const Size(1080, 720);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo last hide'));
    await tester.pumpAndSettle();
    expect(await HiddenPicks('listener').load(), isEmpty);
    expect(find.text('New release'), findsOneWidget);
    expect(account.calls, ['Artist']);
  });
}
