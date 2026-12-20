import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/services/discord_ipc.dart';
import 'package:orchid/services/discord_presence.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/orchid_audio_player.dart';
import 'package:orchid/services/player_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Rpc extends DiscordIpc {
  final activities = <Map<String, Object?>?>[];
  @override
  bool isConnected = false;
  @override
  Future<void> initialize(String applicationId) async => isConnected = true;
  @override
  Future<void> setActivity(Map<String, Object?>? activity) async =>
      activities.add(activity);
  @override
  void dispose() => isConnected = false;
}

class _Audio extends Fake implements OrchidAudioPlayer {
  @override
  bool playing = false;
  @override
  OrchidProcessingState get processingState => OrchidProcessingState.ready;
  @override
  Duration get position => Duration.zero;
  @override
  Duration? get duration => null;
}

class _Player extends Fake with ChangeNotifier implements PlayerService {
  @override
  final _Audio player = _Audio();
  @override
  bool get resolving => false;
  @override
  String? get error => null;
  @override
  TrackResult? current = const TrackResult(
      id: '1',
      title: 'Song',
      artist: 'Artist',
      album: 'Album',
      artworkUrl: 'https://is1-ssl.mzstatic.com/image/600x600bb.jpg',
      sourceId: 'test',
      sourceName: 'Test');
  void play(bool value) {
    player.playing = value;
    notifyListeners();
  }
}

void main() {
  test('Radio normalizes the station type and preserves choice and offset',
      () async {
    final account = OrchidAccount();
    for (final type in ['Genre', 'Era', 'Mood', 'Activity']) {
      await http.runWithClient(
          () => account.radioSongs(type: type, choice: 'R&B', offset: 25),
          () => MockClient((request) async {
                expect(request.url.path, '/radio');
                expect(request.url.queryParameters, {
                  'type': type.toLowerCase(),
                  'choice': 'R&B',
                  'offset': '25'
                });
                return http.Response('{"success":true,"songs":[]}', 200);
              }));
    }
  });
  test('Discord connects only on opt-in, shares playback and clears on pause',
      () async {
    SharedPreferences.setMockInitialValues({});
    final player = _Player();
    final rpc = _Rpc();
    final presence = OrchidDiscordPresence(player, createIpc: () => rpc);
    addTearDown(presence.dispose);
    await pumpEventQueue();
    expect(presence.enabled, isFalse);
    expect(rpc.isConnected, isFalse);
    await presence.setEnabled(true);
    await pumpEventQueue();
    expect(presence.status, startsWith('Connected'));
    expect(rpc.activities, isEmpty);
    player.play(true);
    await pumpEventQueue();
    expect(rpc.activities.single?['details'], 'Song');
    expect(rpc.activities.single?['state'], 'Artist');
    expect(rpc.activities.single?['assets'], {
      'large_image': player.current!.artworkUrl,
      'large_text': 'Album',
    });
    player.current = const TrackResult(
      id: '2',
      title: 'Song',
      artist: 'Artist',
      album: 'Album',
      artworkUrl: 'https://is1-ssl.mzstatic.com/image.jpg?token=private',
      sourceId: 'test',
      sourceName: 'Test',
    );
    player.play(true);
    await pumpEventQueue();
    expect(rpc.activities, hasLength(2));
    expect(rpc.activities.last, isNot(contains('assets')));
    player.play(false);
    await pumpEventQueue();
    expect(rpc.activities.last, isNull);
    await presence.setEnabled(false);
    await pumpEventQueue();
    expect(rpc.isConnected, isFalse);
  }, skip: !OrchidDiscordPresence.supported);
}
