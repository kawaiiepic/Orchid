import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/app.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/screens/mix_builder_screen.dart';
import 'package:orchid/screens/replay_screen.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/music_library.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/player_service.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

TrackResult song(String title) => TrackResult(
    id: title, title: title, artist: 'A', sourceId: 'mock', sourceName: 'Mock');

class Catalog extends AddonService {
  @override
  Future<List<TrackResult>> search(
          List<InstalledAddon> addons, String query) async =>
      [song(query)];
}

class Deck extends PlayerService {
  Deck() : super(addonService: Catalog());
  @override
  Future<void> playTrack(TrackResult track,
      {List<TrackResult>? fromQueue}) async {
    current = track;
    queue = fromQueue!;
  }
}

class History extends OrchidAccount {
  @override
  Future<Map<String, dynamic>> replay(
          {required int year, required int month}) async =>
      {
        'stats': {'plays': listeningRevision.value}
      };
}

void main() {
  test('mix interleaves artists and preserves distinct non-Latin titles', () {
    final result = blendTracks([
      [song('月'), song(' 空 '), song('A')],
      [song('風'), song('空'), song('a')]
    ]);
    expect(result.map((s) => s.title), ['月', '風', ' 空 ', 'A']);
    expect(blendTracks([List.generate(33, (i) => song('$i'))]), hasLength(25));
  });
  testWidgets('preview, play and save use the same songs in order', (t) async {
    SharedPreferences.setMockInitialValues({});
    final deck = Deck();
    final library = MusicLibrary();
    await t.pumpWidget(OrchidApp(
        home: MixBuilderScreen(
            player: deck, library: library, addons: const [])));
    await t.tap(find.text('Jazz, soul'));
    await t.pumpAndSettle();
    await t.tap(find.text('Play mix'));
    await t.pump();
    expect(deck.queue.map((s) => s.title), ['Jazz', 'soul']);
    await t.tap(find.text('Save playlist'));
    await t.pumpAndSettle();
    expect(
        library.playlists
            .singleWhere((p) => p.name == 'Jazz + soul')
            .songs
            .map((s) => s.title),
        ['Jazz', 'soul']);
    expect(find.text('Saved'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    deck.dispose();
    library.dispose();
    await t.pump(const Duration(seconds: 35));
  });
  testWidgets('Replay refreshes in place when the account syncs', (t) async {
    final account = History();
    await t.pumpWidget(OrchidApp(home: ReplayScreen(account: account)));
    await t.pumpAndSettle();
    expect(find.textContaining('first Replay'), findsOneWidget);
    account.listeningRevision.value = 42;
    await t.pumpAndSettle();
    expect(find.text('42'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    account.dispose();
  });
}
