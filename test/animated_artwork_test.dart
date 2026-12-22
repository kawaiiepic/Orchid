import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/services/animated_artwork_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const square = 'https://example.org/square.m3u8';
  const portrait = 'https://example.org/tall.m3u8';
  test('animated covers autoplay by default and respect an explicit opt-out',
      () async {
    SharedPreferences.setMockInitialValues({});
    expect(await ArtworkPreference.read(), isTrue);
    await ArtworkPreference.write(false);
    expect(await ArtworkPreference.read(), isFalse);
    await ArtworkPreference.write(true);
    expect(await ArtworkPreference.read(), isTrue);
  });
  test(
      'prefer the matching layout and try the other stream before falling back to a still',
      () async {
    final service = AnimatedArtworkService.withClient(MockClient((_) async =>
        http.Response(jsonEncode({'url': square, 'url_tall': portrait}), 200)));
    final art = await service.fetch(artist: 'Artist', album: 'Record');
    expect(art!.select(cinema: false, failed: {}), square);
    expect(art.select(cinema: true, failed: {}), portrait);
    expect(art.select(cinema: false, failed: {square}), portrait);
    expect(art.select(cinema: true, failed: {portrait}), square);
    expect(art.select(cinema: true, failed: {portrait, square}), isNull);
  });
  test('retry a missed lookup, then reuse the working album stream', () async {
    int requests = 0;
    final service = AnimatedArtworkService.withClient(MockClient((_) async =>
        ++requests == 1
            ? http.Response('', 404)
            : http.Response(jsonEncode({'url_tall': portrait}), 200)));
    Future<AnimatedArtwork?> fetch() =>
        service.fetch(artist: 'Artist', album: 'Record');
    expect(await fetch(), isNull);
    expect((await fetch())!.select(cinema: false, failed: {}), portrait);
    expect((await fetch())!.portrait, portrait);
    expect(requests, 2);
  });
  test(
      'non-Latin album names keep separate animations, including title-only lookup',
      () async {
    final service = AnimatedArtworkService.withClient(MockClient((req) async {
      final data = req.url.host == 'itunes.apple.com'
          ? {
              'results': [
                {'artistName': '花', 'trackName': '海', 'collectionName': '青'}
              ]
            }
          : {
              'artist': '花',
              'url': req.url.queryParameters['album'] == '青' ? square : portrait
            };
      return http.Response.bytes(utf8.encode(jsonEncode(data)), 200);
    }));
    expect((await service.fetch(artist: '花', title: '海'))!.square, square);
    expect((await service.fetch(artist: '花', album: '赤'))!.square, portrait);
  });
}
