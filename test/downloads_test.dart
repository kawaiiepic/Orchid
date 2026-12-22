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
