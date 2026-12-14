import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/playback_failure.dart';
import 'package:orchid/services/player_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const addon = InstalledAddon(
  baseUrl: 'https://example.test/private-config',
  manifest: AddonManifest(
      id: 'test',
      name: 'Test source',
      version: '1',
      resources: ['search', 'stream']),
);
const track = TrackResult(
  id: 'song',
  title: 'A song',
  artist: 'An artist',
  sourceId: 'test',
  sourceName: 'Test source',
  fromStreamAddon: true,
  addonBaseUrl: 'https://example.test/private-config',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
      '403 reports the provider and operation without leaking its private URL or body',
      () async {
    final client =
        MockClient((_) async => http.Response('secret-response', 403));
    final addons = AddonService(client: client);
    final player = PlayerService(addonService: addons)..setAddons([addon]);
    addTearDown(player.dispose);
    addTearDown(client.close);
    await expectLater(player.playTrack(track), throwsA(isA<PlaybackFailure>()));
    expect(player.playbackLoading, isFalse);
    expect(player.error,
        contains('Test source denied the stream request (HTTP 403)'));
    expect(player.error, isNot(contains('private-config')));
    expect(player.error, isNot(contains('secret-response')));
    await player.togglePlayPause();
    expect(player.error, contains('HTTP 403'));
  });

  test('failed match search preserves the HTTP reason but a preview still wins',
      () async {
    final client = MockClient((_) async => http.Response('{}', 401));
    final addons = AddonService(client: client);
    addTearDown(client.close);
    const catalogTrack = TrackResult(
        id: 'catalog',
        title: 'A song',
        artist: 'An artist',
        sourceId: 'catalog',
        sourceName: 'Catalog');
    await expectLater(
        addons.resolvePlayback(catalogTrack, [addon]),
        throwsA(
          isA<PlaybackFailure>().having((e) => e.message, 'message',
              contains('search request (HTTP 401)')),
        ));
    await expectLater(
        addons.resolvePlayback(catalogTrack, []),
        throwsA(
          isA<PlaybackFailure>().having((e) => e.message, 'message',
              contains('No streaming add-on is installed')),
        ));
    const withPreview = TrackResult(
        id: 'catalog',
        title: 'A song',
        artist: 'An artist',
        sourceId: 'catalog',
        sourceName: 'Catalog',
        previewUrl: 'https://example.test/preview.m4a');
    final result = await addons.resolvePlayback(withPreview, [addon]);
    expect(result.quality, 'preview');
  });

  test('native playback status is shown without the signed stream URL', () {
    final error = PlaybackFailure.audio(
        Exception('HTTP/1.1 403 for https://example.test/signed'),
        source: 'Test source');
    expect(error.message, contains('HTTP 403'));
    expect(error.message, isNot(contains('signed')));
  });
}
