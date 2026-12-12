import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/services/lyrics_service.dart';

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
}
