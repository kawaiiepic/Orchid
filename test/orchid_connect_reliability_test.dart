import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/orchid_audio_player.dart';
import 'package:orchid/services/orchid_connect.dart';
import 'package:orchid/services/player_service.dart';

typedef Json = Map<String, dynamic>;

class _Account extends OrchidAccount {
  @override
  bool get signedIn => username != null;
  void switchTo(String? name) {
    username = name;
    email = name == null ? null : '$name@example.org';
    notifyListeners();
  }

  bool expired = false;
  final posts = <String>[];
  Future<Json>? createResponse, jamResponse, commandsResponse;
  @override
  Future<Json> connectPost(String path, Json body) async {
    posts.add(path);
    if (path == '/jams') return await createResponse ?? {'jamId': 'HOST'};
    return {};
  }

  @override
  Future<Json> connectPut(String path, Json body) async => {};
  @override
  Future<Json> connectGet(String path) async {
    if (path == '/devices') {
      return {
        'devices': [
          {'id': 'other-device'}
        ]
      };
    }
    if (path.endsWith('/commands')) return await commandsResponse ?? {};
    if (expired) throw const OrchidAuthException(404, "Jam ended");
    return await jamResponse ??
        {
          'jam': {'name': 'Party', 'listeners': 4, 'playback': {}}
        };
  }
}

class _Audio extends Fake implements OrchidAudioPlayer {
  @override
  bool playing = false;
  @override
  Duration position = Duration.zero;
}

class _Player extends Fake implements PlayerService {
  @override
  final player = _Audio();
  @override
  TrackResult? current;
  @override
  List<TrackResult> queue = [];
  @override
  int queueIndex = -1;
  @override
  bool shuffleEnabled = true;
  @override
  OrchidRepeatMode repeatMode = OrchidRepeatMode.off;
  @override
  Future<List<TrackResult>> Function()? radioNextBatch;
  final loads = <int>[];
  @override
  Future<void> playQueueIndex(int index) async {
    loads.add(index);
    queueIndex = index;
    current = queue[index];
  }

  @override
  void clearUpcoming() {
    queue = queue.take(queueIndex + 1).toList();
  }

  @override
  void restoreRemoteOptions(
      {required bool shuffle, required OrchidRepeatMode repeat}) {
    shuffleEnabled = shuffle;
    repeatMode = repeat;
  }
}

TrackResult _song(int i) => TrackResult(
    id: '$i',
    title: 'Song $i',
    artist: 'Artist',
    sourceId: 'test',
    sourceName: 'Test');
Json _snapshot(List<TrackResult> queue, int index) {
  final player = _Player()
    ..queue = queue
    ..queueIndex = index
    ..current = queue[index];
  final connect = OrchidConnect(_Account(), player);
  final state = connect.playback;
  connect.dispose();
  return state;
}

Json _transfer(Json state) => {
      'commands': [
        {'type': 'transfer', 'sourceId': 'other-device', 'playback': state}
      ]
    };

void main() {
  late _Account account;
  late _Player player;
  late OrchidConnect connect;
  setUp(() {
    account = _Account()..switchTo('alice');
    player = _Player();
    connect = OrchidConnect(account, player)..deviceId = 'my-device';
    addTearDown(connect.dispose);
  });
  void expectCleared() {
    expect(connect.jamId, isNull);
    expect(connect.jamName, isNull);
    expect(connect.jamHost, isFalse);
    expect(connect.jamListeners, 0);
    expect(connect.working, isFalse);
  }

  test('signout clears host state and devices before the next heartbeat',
      () async {
    await connect.createJam();
    await connect.refresh();
    expect(connect.jamHost, isTrue);
    expect(connect.devices, isNotEmpty);
    account.switchTo(null);
    expectCleared();
    expect(connect.devices, isEmpty);
  });
  test(
      'direct account switch clears guest state, unrelated notifications preserve it',
      () async {
    await connect.joinJam('code');
    account.switchTo('alice');
    expect(connect.jamListeners, 4);
    account.switchTo('bob');
    expectCleared();
  });
  test('late creation cannot resurrect a Jam across signout and login',
      () async {
    final pending = Completer<Json>();
    account.createResponse = pending.future;
    final creating = connect.createJam();
    account.switchTo(null);
    account.switchTo('alice');
    pending.complete({'jamId': 'LATE'});
    await creating;
    expectCleared();
  });
  test('leaving ignores late guest playback and metadata', () async {
    final pending = Completer<Json>();
    account.jamResponse = pending.future;
    final joining = connect.joinJam('first');
    await pumpEventQueue();
    expect(connect.jamId, 'FIRST');
    await connect.leaveJam();
    pending.complete({
      'jam': {
        'name': 'Late',
        'listeners': 9,
        'playback': _snapshot([_song(1)], 0)
      }
    });
    await joining;
    expectCleared();
    expect(player.loads, isEmpty);
  });
  test(
      'an old command poll cannot apply playback or acknowledge as another account',
      () async {
    final pending = Completer<Json>();
    account.commandsResponse = pending.future;
    final polling = connect.refresh();
    await pumpEventQueue();
    account.switchTo('bob');
    pending.complete(_transfer(_snapshot([_song(0)], 0)));
    await polling;
    expect(player.loads, isEmpty);
    expect(account.posts, ['/devices/heartbeat']);
    expect(connect.devices, isEmpty);
  });
  test('an older Jam response cannot overwrite a newer membership', () async {
    final pending = Completer<Json>();
    account.jamResponse = pending.future;
    final joining = connect.joinJam('first');
    await pumpEventQueue();
    await connect.createJam();
    pending.complete({
      'jam': {
        'name': 'Old',
        'listeners': 9,
        'playback': _snapshot([_song(1)], 0)
      }
    });
    await joining;
    expect(connect.jamId, 'HOST');
    expect(connect.jamName, "alice's Jam");
    expect(connect.jamHost, isTrue);
    expect(connect.jamListeners, 0);
    expect(player.loads, isEmpty);
  });
  test('server expiration clears guest state', () async {
    await connect.joinJam('code');
    account.expired = true;
    await connect.refresh();
    expectCleared();
    expect(connect.error, 'Jam ended');
  });
  test('queues beyond 100 transfer intact if they fit', () {
    final state = _snapshot(List.generate(150, _song), 135);
    expect(state['queue'], hasLength(150));
    expect(state['queueIndex'], 135);
  });
  test(
      'oversized queues retain the current song and neighbors within server limit',
      () {
    final state = _snapshot(List.generate(1600, _song), 1300);
    expect(jsonEncode(state).length, lessThanOrEqualTo(50000));
    final queue = state['queue'] as List;
    final index = state['queueIndex'] as int;
    expect(queue[index - 1]['id'], '1299');
    expect(queue[index]['id'], '1300');
    expect(queue[index + 1]['id'], '1301');
  });
  test('transfer loads the selected duplicate once with sender order intact',
      () async {
    final state = _snapshot([_song(1), _song(2), _song(1), _song(3)], 2);
    account.commandsResponse = Future.value(_transfer(state));
    await connect.refresh();
    expect(connect.error, isNull);
    expect(player.loads, [2]);
    expect(player.queueIndex, 2);
    expect(player.queue.map((t) => t.id), ['1', '2', '1', '3']);
    expect(account.posts.last, endsWith('/transfer-complete'));
  });
  test('same current song updates queue and duplicate index without a reload',
      () async {
    player
      ..current = _song(1)
      ..queue = [_song(1), _song(7)]
      ..queueIndex = 0;
    final state = _snapshot([_song(1), _song(2), _song(1), _song(3)], 2);
    account.commandsResponse = Future.value(_transfer(state));
    await connect.refresh();
    expect(connect.error, isNull);
    expect(player.loads, isEmpty);
    expect(player.queueIndex, 2);
    expect(player.queue.map((t) => t.id), ['1', '2', '1', '3']);
    account.commandsResponse = Future.value(
        _transfer(_snapshot([_song(1), _song(2), _song(1), _song(4)], 2)));
    await connect.refresh();
    expect(player.queue.last.id, '4');
    expect(player.loads, isEmpty);
  });
}
