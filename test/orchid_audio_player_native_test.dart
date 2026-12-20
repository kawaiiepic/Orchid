import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/services/orchid_audio_player.dart';

void main() {
  test('a stalled open does not block playback on a replacement engine',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final stalled = Completer<void>();
    final release = Completer<void>();
    server.listen((request) async {
      if (!stalled.isCompleted) stalled.complete();
      await release.future;
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
    });
    final dir = await Directory.systemTemp.createTemp('orchid-audio');
    final wav = ByteData(44 + 44100 * 2);
    void label(int offset, String value) =>
        wav.buffer.asUint8List().setAll(offset, value.codeUnits);
    label(0, 'RIFF');
    wav.setUint32(4, wav.lengthInBytes - 8, Endian.little);
    label(8, 'WAVEfmt ');
    wav.setUint32(16, 16, Endian.little);
    wav.setUint16(20, 1, Endian.little);
    wav.setUint16(22, 1, Endian.little);
    wav.setUint32(24, 44100, Endian.little);
    wav.setUint32(28, 88200, Endian.little);
    wav.setUint16(32, 2, Endian.little);
    wav.setUint16(34, 16, Endian.little);
    label(36, 'data');
    wav.setUint32(40, wav.lengthInBytes - 44, Endian.little);
    final file = await File('${dir.path}/silence.wav')
        .writeAsBytes(wav.buffer.asUint8List());
    final player = OrchidAudioPlayer();
    final progress = player.positionStream.firstWhere((v) => v > Duration.zero);
    final old = player
        .openTrack('http://127.0.0.1:${server.port}/stall.mp3', 'old')
        .catchError((Object _) {});
    try {
      await stalled.future.timeout(const Duration(seconds: 5));
      // setVolume synchronously takes the native queue lock. Even a command
      // queued behind a stuck open must leave the UI timer free to run.
      final clock = Stopwatch()..start();
      final volume = player.setVolume(0.5).catchError((Object _) {});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(clock.elapsed, lessThan(const Duration(seconds: 1)));
      await player.recoverEngine();
      await volume.timeout(const Duration(seconds: 1));
      await player.setCrossfade(Duration.zero);
      await player.setNormalization(false);
      await player.setEq(List.filled(10, 0.0));
      await player.setRepeatOne(false);
      await player.openTrack(file.path, 'new');
      await player.setVolume(0);
      await player.play();
      await progress.timeout(const Duration(seconds: 3));
      expect(player.playing, isTrue);
      await player.pause();
      expect(player.playing, isFalse);
    } finally {
      release.complete();
      await server.close(force: true);
      await old.timeout(const Duration(seconds: 5));
      await player.dispose();
      await dir.delete(recursive: true);
    }
  }, skip: !const bool.fromEnvironment('ORCHID_NATIVE_AUDIO_TEST'));

  test('the native audio engine rejects a forbidden stream instead of pausing',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = server.listen((request) async {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
    });
    final player = OrchidAudioPlayer();
    try {
      await expectLater(
        player.openTrack('http://127.0.0.1:${server.port}/audio.mp3', 'test'),
        throwsA(isA<StateError>()),
      );
      expect(player.playing, isFalse);
      await expectLater(player.play(), throwsA(isA<StateError>()));
    } finally {
      await server.close(force: true);
      await requests.cancel();
      await player.dispose();
    }
  }, skip: !const bool.fromEnvironment('ORCHID_NATIVE_AUDIO_TEST'));
}
