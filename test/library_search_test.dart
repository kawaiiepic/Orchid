import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/screens/search_screen.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/library_search.dart';
import 'package:orchid/services/music_library.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/player_service.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Account extends OrchidAccount {
  final requests = <String>[];
  final pending = Completer<Map<String, dynamic>>();

  @override
  Future<Map<String, dynamic>> searchAppleCatalog(String query) {
    requests.add(query);
    return pending.future;
  }
}

void main() {
  test('local search matches across metadata and deduplicates collections', () {
    const song = SavedSong('Blue Moon', 'Rose', album: 'Dusk', duration: 184);
    final library = MusicLibrary()
      ..playlists.addAll([
        MusicPlaylist(
            id: MusicLibrary.libraryPlaylistId,
            name: 'Library',
            songs: [
              song,
              const SavedSong('Sunset', 'Rose', album: 'Dusk'),
            ]),
        MusicPlaylist(id: '1', name: 'Moon Light', songs: [
          song,
          const SavedSong('東京', '夜'),
        ]),
      ])
      ..savedArtists['名前'] = null
      ..favorites.addAll([song, const SavedSong('Strawberry', 'Roses')])
      ..recentlyPlayed.add(const SavedSong('Unsaved', 'Singer'));
    final result = LibrarySearch(library, 'rose moon BLUE');
    expect(result.tracks.single.duration, 184);
    expect(result.tracks.single.id, startsWith(song.key));
    expect(LibrarySearch(library, 'dusk').albums.single.id, isNull);
    expect(LibrarySearch(library, '名前').artists, ['名前']);
    expect(LibrarySearch(library, '東京').tracks.single.artist, '夜');
    expect(LibrarySearch(library, 'straw').tracks.single.title, 'Strawberry');
    expect(LibrarySearch(library, 'unsaved').tracks, isEmpty);
    expect(LibrarySearch(library, 'library').playlists, isEmpty);
    expect(LibrarySearch(library, 'moon-light').playlists.single.id, '1');
    expect(LibrarySearch(library, ' ').tracks, isEmpty);
    final downloaded = LibrarySearch(library, 'Moon', downloads: const [
      song,
      SavedSong('Blue Moon', 'Rose', album: 'Live'),
    ]);
    expect(downloaded.tracks.map((track) => track.album), ['Dusk', 'Live']);
    expect(downloaded.tracks.map((track) => track.id).toSet(), hasLength(2));
  });

  for (final width in [390.0, 1100.0]) {
    testWidgets('library search isolates requests and history at width $width',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'orchid_recent_searches_v1': ['Catalog term'],
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final library = MusicLibrary()
        ..playlists.add(MusicPlaylist(id: '1', name: 'Soft Sounds'));
      final account = _Account();
      final addons = AddonService();
      final player = PlayerService(addonService: addons);
      addTearDown(player.dispose);
      await tester.pumpWidget(ShadcnApp(
          home: SearchScreen(
        header: const SizedBox.shrink(),
        account: account,
        player: player,
        library: library,
        addons: const [],
        addonService: addons,
      )));
      await tester.pumpAndSettle();
      expect(find.text('Catalog term'), findsOneWidget);
      final field = find.byType(EditableText);
      await tester.enterText(field, 'Soft');
      await tester.pump(const Duration(milliseconds: 650));
      expect(account.requests, ['Soft']);
      await tester.tap(find.text('Your Library'));
      await tester.pumpAndSettle();
      account.pending.complete({
        'artists': [
          {'name': 'Stale artist'}
        ]
      });
      await tester.pump();
      expect(find.text('Stale artist'), findsNothing);
      expect(find.text('Soft Sounds'), findsOneWidget);
      await tester.enterText(field, 'none');
      await tester.pump();
      expect(find.text('No matches in your library'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.enterText(field, '');
      await tester.pumpAndSettle();
      expect(find.text('Catalog term'), findsNothing);
      expect(find.text('none'), findsOneWidget);
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(find.text('none'), findsNothing);
      await tester.tap(find.text('Catalog'));
      await tester.pumpAndSettle();
      expect(find.text('Catalog term'), findsOneWidget);
      if (width > 850) {
        await tester.tap(
            find.bySemanticsLabel('Remove Catalog term from recent searches'));
        await tester.pumpAndSettle();
        expect(find.text('Catalog term'), findsNothing);
      }
      expect(account.requests, ['Soft']);
    });
  }
}
