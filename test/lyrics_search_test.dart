import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/app.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/screens/full_player_screen.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/lyrics_service.dart';
import 'package:orchid/services/player_service.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('lyrics search queries LRCLIB and offers plain and synced versions',
      () async {
    final client = MockClient((request) async {
      expect(request.url.host, 'lrclib.net');
      expect(request.url.path, '/api/search');
      expect(request.url.queryParameters, {
        'track_name': 'Everything in Its Right Place',
        'artist_name': 'Radiohead',
      });
      return http.Response(
          jsonEncode([
            {
              'trackName': 'Everything in Its Right Place',
              'artistName': 'Radiohead',
              'albumName': 'Kid A',
              'duration': 251.8,
              'syncedLyrics': '[00:01.00]First line\n[00:03.00]Second line',
            },
            {'name': 'Acoustic version', 'plainLyrics': 'A plain lyric'},
            {
              'trackName': 'Instrumental',
              'instrumental': true,
              'plainLyrics': 'Ignored'
            },
            {'trackName': 'Invalid payload', 'syncedLyrics': []},
          ]),
          200);
    });
    final matches = await LyricsService(client: client).searchLyrics(
      title: ' Everything in Its Right Place ',
      artist: ' Radiohead ',
    );
    expect(matches, hasLength(2));
    expect(matches.first.album, 'Kid A');
    expect(matches.first.duration, 252);
    expect(matches.first.lyrics.hasSync, isTrue);
    expect(matches.last.lyrics.hasSync, isFalse);
    expect(matches.last.lyrics.displayText, 'A plain lyric');
  });

  test(
      'blank queries avoid the network and a provider failure is not an empty result',
      () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      expect(request.url.queryParameters, {'track_name': 'Example'});
      return http.Response('', 503);
    });
    final service = LyricsService(client: client);
    expect(await service.searchLyrics(title: ' '), isEmpty);
    expect(calls, 0);
    await expectLater(service.searchLyrics(title: 'Example'), throwsStateError);
    expect(calls, 1);
  });

  testWidgets(
      'lyrics search lets a compact phone select a result above the keyboard',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final client = MockClient((_) async => http.Response(
        jsonEncode([
          {
            'trackName': 'Studio version',
            'artistName': 'Artist',
            'syncedLyrics': '[00:00.00]Selected lyric'
          },
        ]),
        200));
    final player = PlayerService(
        addonService: AddonService(),
        lyricsService: LyricsService(client: client))
      ..current = const TrackResult(
          id: 'one',
          title: 'Test',
          artist: 'Artist',
          sourceId: 'test',
          sourceName: 'Test');
    addTearDown(player.dispose);
    await tester.pumpWidget(OrchidApp(home: FullPlayerScreen(player: player)));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Lyrics'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Search lyrics'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    tester.view.viewInsets = const FakeViewPadding(bottom: 236);
    await tester.pump();
    final match = find.text('Studio version');
    await tester.ensureVisible(match);
    await tester.pump();
    expect(tester.getBottomRight(match).dy, lessThanOrEqualTo(568 - 236));
    await tester.tap(match);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(player.lyrics?.lines.single.text, 'Selected lyric');
    expect(tester.takeException(), isNull);
  });
}
