import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:orchid/services/addon_service.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/player_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/services/downloads.dart';
import 'package:orchid/widgets/download_list.dart';
import 'package:orchid/widgets/download_status.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart'
    show ShadcnApp, Image, FileImage;
import 'package:orchid/services/playback_failure.dart';

void main() {
  late Directory root;
  late Downloads store;
  const song = TrackResult(
      id: '1',
      title: 'Song',
      artist: 'Artist',
      album: 'Album',
      sourceId: 'addon',
      sourceName: 'Source');
  const audio = StreamInfo(url: 'https://example.org/music?token=private');
  final data = [...'RIFF0000WAVE'.codeUnits, ...List.filled(64, 0)];
  setUp(() async {
    root = await Directory.systemTemp.createTemp('orchid-downloads');
    store = Downloads(
        root: root,
        clientFactory: () =>
            MockClient((_) async => http.Response.bytes(data, 200)));
    await store.select('one');
  });
  tearDown(() => root.delete(recursive: true));

  test('downloads survive restart without persisting stream credentials',
      () async {
    await store.save(song, () async => audio);
    expect(store.bytes, data.length);
    final restored = Downloads(root: root);
    await restored.select('one');
    final local = await restored.lookup(song);
    expect(await File(local!.url).readAsBytes(), data);
    final json = await root
        .list(recursive: true)
        .firstWhere((f) => f.path.endsWith('.json'));
    expect(await File(json.path).readAsString(), isNot(contains('private')));
    await restored.select('two');
    expect(await restored.lookup(song), isNull);
    await restored.select('one');
    await restored.remove(restored.songs.single);
    expect(await restored.lookup(song), isNull);
    expect(await File(local.url).exists(), isFalse);
  });
  const illustrated = TrackResult(
      id: '1',
      title: 'Song',
      artist: 'Artist',
      album: 'Album',
      artworkUrl: 'https://example.org/cover.png',
      sourceId: 'addon',
      sourceName: 'Source');
  final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=');

  test(
      'artwork is local after restart, scoped by account and removed with audio',
      () async {
    store = Downloads(
        root: root,
        clientFactory: () => MockClient((request) async => http.Response.bytes(
            request.url.path == '/music' ? data : png, 200)));
    await store.select('one');
    await store.save(illustrated, () async => audio);
    final saved = Downloads.songOf(song);
    expect(await store.artworkFor(saved)!.readAsBytes(), png);
    expect(store.bytes, data.length + png.length);
    final restored =
        Downloads(root: root, clientFactory: () => throw StateError('Offline'));
    await restored.select('two');
    expect(restored.artworkFor(saved), isNull);
    await restored.select('one');
    final cover = restored.artworkFor(saved)!;
    expect(await cover.readAsBytes(), png);
    expect(restored.bytes, data.length + png.length);
    await restored.remove(saved);
    expect(await cover.exists(), isFalse);
    expect(restored.artworkFor(saved), isNull);
    expect(restored.bytes, 0);
  });

  test(
      'legacy audio with no cover can be repaired without downloading audio again',
      () async {
    await store.save(song, () async => audio);
    var requests = 0;
    final restored = Downloads(
        root: root,
        artworkLookup: (_) async => illustrated.artworkUrl,
        clientFactory: () => MockClient((request) async {
              requests++;
              expect(request.url.path, '/cover.png');
              return http.Response.bytes(png, 200);
            }));
    await restored.select('one');
    expect(requests, 0);
    await restored.restoreArtwork();
    await restored.restoreArtwork();
    expect(requests, 1);
    expect(
        await restored.artworkFor(Downloads.songOf(song))!.readAsBytes(), png);
    expect(await restored.lookup(song), isNotNull);
  });

  test('an invalid cover response cannot break an audio download', () async {
    store = Downloads(
        root: root,
        clientFactory: () => MockClient((request) async =>
            request.url.path == '/music'
                ? http.Response.bytes(data, 200)
                : http.Response('<html>Sign in</html>', 200)));
    await store.select('one');
    await store.save(illustrated, () async => audio);
    expect(await store.lookup(song), isNotNull);
    expect(store.artworkFor(Downloads.songOf(song)), isNull);
    expect(store.bytes, data.length);
  });

  test('late artwork response cannot leak into a different account', () async {
    final started = Completer<void>();
    final result = Completer<http.Response>();
    store = Downloads(
        root: root,
        clientFactory: () => MockClient((request) async {
              if (request.url.path == '/music') {
                return http.Response.bytes(data, 200);
              }
              started.complete();
              return result.future;
            }));
    await store.select('one');
    final saving = store.save(illustrated, () async => audio);
    await started.future;
    await store.select('two');
    result.complete(http.Response.bytes(png, 200));
    await saving;
    expect(store.artworkFor(Downloads.songOf(song)), isNull);
    expect(store.songs, isEmpty);
  });

  testWidgets('Downloaded rows use the local cover and update when removed',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    store = Downloads(
        root: root,
        clientFactory: () => MockClient((request) async => http.Response.bytes(
            request.url.path == '/music' ? data : png, 200)));
    await tester.runAsync(() async {
      await store.select('one');
      await store.save(illustrated, () async => audio);
    });
    final account = OrchidAccount();
    final service = AddonService(downloads: store)..configure(account);
    final player = PlayerService(addonService: service);
    addTearDown(player.dispose);
    addTearDown(account.dispose);
    await tester.pumpWidget(ShadcnApp(home: DownloadList(player: player)));
    await tester.pump();
    expect(find.byType(DownloadStatus), findsOneWidget);
    expect(find.bySemanticsLabel('Downloaded'), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<FileImage>());
    expect((image.image as FileImage).file.path,
        store.artworkFor(Downloads.songOf(illustrated))!.path);
    await tester.runAsync(() => store.remove(Downloads.songOf(illustrated)));
    await tester.pump();
    expect(find.byType(DownloadCover), findsNothing);
    expect(find.byType(DownloadStatus), findsNothing);
  });

  test('rejects preview and segmented playback', () async {
    for (final stream in [
      const StreamInfo(url: 'https://example.org/song', quality: 'preview'),
      const StreamInfo(url: 'https://example.org/playlist.m3u8'),
    ]) {
      await expectLater(store.save(song, () async => stream),
          throwsA(isA<PlaybackFailure>()));
    }
    expect(store.songs, isEmpty);
  });
  test('invalid responses leave no partial files', () async {
    store = Downloads(
        root: root,
        clientFactory: () => MockClient(
            (_) async => http.Response('<html>Not audio</html>', 200)));
    await store.select('one');
    await expectLater(
        store.save(song, () async => audio), throwsA(isA<PlaybackFailure>()));
    expect(await root.list(recursive: true).where((f) => f is File).isEmpty,
        isTrue);
  });
  test('missing audio falls back to normal resolution', () async {
    await store.save(song, () async => audio);
    await File((await store.lookup(song))!.url).delete();
    expect(await store.lookup(song), isNull);
    expect(store.songs, isEmpty);
  });

  test('restored download plays through the native player without a provider',
      () async {
    SharedPreferences.setMockInitialValues({});
    final bytes = ByteData(44 + 44100 * 2);
    void label(int offset, String text) =>
        bytes.buffer.asUint8List().setAll(offset, text.codeUnits);
    label(0, 'RIFF');
    bytes.setUint32(4, bytes.lengthInBytes - 8, Endian.little);
    label(8, 'WAVEfmt ');
    bytes.setUint32(16, 16, Endian.little);
    bytes.setUint16(20, 1, Endian.little);
    bytes.setUint16(22, 1, Endian.little);
    bytes.setUint32(24, 44100, Endian.little);
    bytes.setUint32(28, 88200, Endian.little);
    bytes.setUint16(32, 2, Endian.little);
    bytes.setUint16(34, 16, Endian.little);
    label(36, 'data');
    bytes.setUint32(40, bytes.lengthInBytes - 44, Endian.little);
    store = Downloads(
        root: root,
        clientFactory: () => MockClient(
            (_) async => http.Response.bytes(bytes.buffer.asUint8List(), 200)));
    await store.select('one');
    await store.save(song, () async => audio);
    final service = AddonService(downloads: Downloads(root: root))
      ..configure(OrchidAccount());
    await service.downloads.select('one');
    final player = PlayerService(addonService: service);
    addTearDown(player.dispose);
    const offline = TrackResult(
        id: 'local',
        title: 'Song',
        artist: 'Artist',
        album: 'Album',
        sourceId: 'orchid-download',
        sourceName: 'Downloaded');
    final progress =
        player.player.positionStream.firstWhere((p) => p > Duration.zero);
    await player.playTrack(offline);
    await progress.timeout(const Duration(seconds: 3));
    expect(player.sourceLabel, 'Downloaded');
    expect(player.hasNext, isFalse);
    player.clearSession();
    expect(player.current, isNull);
    expect(player.queue, isEmpty);
  }, skip: !const bool.fromEnvironment('ORCHID_NATIVE_AUDIO_TEST'));
}
