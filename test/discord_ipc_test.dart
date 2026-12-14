import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/services/discord_ipc.dart';
import 'package:orchid/services/discord_presence.dart';

Uint8List frame(int opcode, Map<String, Object?> message) {
  final payload = utf8.encode(jsonEncode(message));
  final header = ByteData(8)
    ..setUint32(0, opcode, Endian.little)
    ..setUint32(4, payload.length, Endian.little);
  return Uint8List.fromList([...header.buffer.asUint8List(), ...payload]);
}

Stream<(int, Map<String, dynamic>)> frames(Stream<Uint8List> bytes) async* {
  var data = <int>[];
  await for (final chunk in bytes) {
    data.addAll(chunk);
    while (data.length >= 8) {
      final header =
          ByteData.sublistView(Uint8List.fromList(data.sublist(0, 8)));
      final length = header.getUint32(4, Endian.little);
      if (data.length < 8 + length) break;
      yield (
        header.getUint32(0, Endian.little),
        jsonDecode(utf8.decode(data.sublist(8, 8 + length)))
            as Map<String, dynamic>
      );
      data = data.sublist(8 + length);
    }
  }
}

void main() {
  test('local IPC handshakes, responds to ping, publishes and clears activity',
      () async {
    final dir = await Directory.systemTemp.createTemp('orchid-ipc-');
    final path = '${dir.path}/discord-ipc-0';
    final server = await ServerSocket.bind(
        InternetAddress(path, type: InternetAddressType.unix), 0);
    final rpc = DiscordIpc(paths: [path]);
    Socket? peer;
    final finished = Completer<void>();
    final activityUpdates = <Object?>[];
    final connections = server.listen((socket) async {
      peer = socket;
      try {
        await for (final (opcode, payload) in frames(socket)) {
          if (opcode == 0) {
            expect(payload, {'v': 1, 'client_id': '1581892395505680406'});
            final ready = frame(1, {'evt': 'READY'});
            socket.add(ready.sublist(0, 3));
            await socket.flush();
            await Future<void>.delayed(const Duration(milliseconds: 10));
            socket.add([
              ...ready.sublist(3),
              ...frame(3, {'ping': true})
            ]);
          } else if (opcode == 4) {
            expect(payload, {'ping': true});
          } else {
            expect(payload['cmd'], 'SET_ACTIVITY');
            activityUpdates.add(payload['args']['activity']);
            socket.add(frame(1, {'nonce': payload['nonce']}));
            if (activityUpdates.length == 2) finished.complete();
          }
        }
      } catch (error, stack) {
        if (!finished.isCompleted) finished.completeError(error, stack);
      }
    });
    try {
      await rpc.initialize(OrchidDiscordPresence.applicationId);
      expect(rpc.isConnected, isTrue);
      final activity = {'type': 2, 'details': 'Title', 'state': 'Artist'};
      await rpc.setActivity(activity);
      await rpc.setActivity(null);
      await finished.future.timeout(const Duration(seconds: 3));
      expect(activityUpdates, [activity, null]);
    } finally {
      rpc.dispose();
      peer?.destroy();
      await connections.cancel();
      await server.close();
      await dir.delete(recursive: true);
    }
  }, skip: !DiscordIpc.isAvailable);
}
