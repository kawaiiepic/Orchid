import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/playback_failure.dart';

const aero = InstalledAddon(
  baseUrl: 'https://aero.test/private-config',
  manifest: AddonManifest(
      id: 'aero', name: 'Aero', version: '1', resources: ['search', 'stream']),
);
const other = InstalledAddon(
  baseUrl: 'https://other.test',
  manifest: AddonManifest(
      id: 'other',
      name: 'Other',
      version: '1',
      resources: ['search', 'stream']),
);
const catalog = TrackResult(
    id: 'catalog-id',
    title: 'Song',
    artist: 'Artist',
    sourceId: 'catalog',
    sourceName: 'Catalog');
const direct = TrackResult(
    id: 'aero-id',
    title: 'Song',
    artist: 'Artist',
    sourceId: 'aero',
    sourceName: 'Aero',
    fromStreamAddon: true,
    addonBaseUrl: 'https://aero.test/private-config');
const tracks =
    '{"tracks":[{"id":"addon-id","title":"Song","artist":"Artist"}]}';
const stream = '{"url":"https://audio.test/audio.flac"}';

void main() {
  test('overlapping playback and prefetch share a stream request', () async {
    var requests = 0;
    final response = Completer<http.Response>();
    final client = MockClient((_) {
      requests++;
      return response.future;
    });
    addTearDown(client.close);
    final service = AddonService(client: client);
    final first = service.resolvePlayback(direct, [aero]);
    final second = service.resolvePlayback(direct, [aero]);
    response.complete(http.Response(stream, 200));
    expect((await first).url, (await second).url);
    expect(requests, 1);
    await service.resolvePlayback(direct, [aero]);
    expect(requests, 2);
  });

  test('short cooldowns round up to the next second', () {
    final failure = PlaybackFailure.source(
        'Aero',
        const AddonRequestFailure(
          'stream',
          429,
          retryAfter: Duration(milliseconds: 12300),
        ));
    expect(failure.message, contains('in 13 seconds'));
  });

  test(
      'search 429 pauses both browse and playback and keeps other sources available',
      () async {
    var now = DateTime.utc(2026, 1, 1);
    var aeroRequests = 0;
    final client = MockClient((request) async {
      if (request.url.host == 'aero.test') {
        aeroRequests++;
        if (aeroRequests == 1) {
          return http.Response('private-config', 429,
              headers: {'Retry-After': '90'});
        }
        expect(request.url.path, '/private-config/stream/aero-id');
        return http.Response(stream, 200);
      }
      expect(request.url.host, 'other.test');
      return http.Response(
          request.url.path == '/search' ? tracks : stream, 200);
    });
    addTearDown(client.close);
    final service = AddonService(client: client, now: () => now);
    final limited = <String>[];
    final results = await service.searchCatalogSongs(
        'Song', [aero, other], [catalog],
        onRateLimited: limited.add);
    expect(limited, ['Aero']);
    expect(results.single.sourceName, 'Other');
    await expectLater(
        service.resolvePlayback(direct, [aero]),
        throwsA(isA<PlaybackFailure>().having(
            (error) => error.message,
            'message',
            allOf(contains('HTTP 429'), contains('2 minutes'),
                isNot(contains('private-config'))))));
    expect((await service.resolvePlayback(direct, [aero, other])).url,
        contains('audio.test'));
    now = now.add(const Duration(seconds: 89));
    await service.searchCatalogSongs('Artist Song', [aero], [catalog]);
    expect(aeroRequests, 1);
    now = now.add(const Duration(seconds: 1));
    await service.resolvePlayback(direct, [aero]);
    expect(aeroRequests, 2);
  });

  for (final useDate in [true, false]) {
    test(
        'stream 429 is not retried and honors ${useDate ? 'HTTP date' : 'default cooldown'}',
        () async {
      var now = DateTime.utc(2026, 1, 1);
      var requests = 0;
      final wait = Duration(seconds: useDate ? 90 : 60);
      final client = MockClient((request) async {
        requests++;
        if (requests != 1) return http.Response(tracks, 200);
        return http.Response('', 429, headers: {
          'retry-after': useDate ? HttpDate.format(now.add(wait)) : 'invalid'
        });
      });
      addTearDown(client.close);
      final service = AddonService(client: client, now: () => now);
      await expectLater(service.resolvePlayback(direct, [aero]),
          throwsA(isA<PlaybackFailure>()));
      expect(requests, 1);
      now = now.add(wait - const Duration(seconds: 1));
      await service.searchCatalogSongs('Song', [aero], [catalog]);
      expect(requests, 1);
      now = now.add(const Duration(seconds: 1));
      final result =
          await service.searchCatalogSongs('Song', [aero], [catalog]);
      expect(result.single.sourceName, 'Aero');
      expect(requests, 2);
    });
  }

  test('identical searches share the request and successful results expire',
      () async {
    var now = DateTime.utc(2026, 1, 1);
    var calls = 0;
    final response = Completer<http.Response>();
    final client = MockClient((_) {
      calls++;
      return response.future;
    });
    addTearDown(client.close);
    final service = AddonService(client: client, now: () => now);
    final first = service.searchCatalogSongs('Artist Song', [aero], [catalog]);
    final second =
        service.searchCatalogSongs(' artist   song ', [aero], [catalog]);
    response.complete(http.Response(tracks, 200));
    for (final rows in await Future.wait([first, second])) {
      expect(rows.single.sourceName, 'Aero');
    }
    await service.searchCatalogSongs('Artist Song', [aero], [catalog]);
    expect(calls, 1);
    now = now.add(const Duration(minutes: 2));
    await service.searchCatalogSongs('Artist Song', [aero], [catalog]);
    expect(calls, 2);
  });
}
