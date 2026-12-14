import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/services/orchid_audio_player.dart';

void main() {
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
