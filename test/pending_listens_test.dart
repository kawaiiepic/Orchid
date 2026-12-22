import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/services/orchid_account.dart';
import 'package:orchid/services/pending_listens.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  late OrchidAccount account;
  late List<http.Request> posts;
  late bool offline;
  late Future<int> Function() status;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    account = OrchidAccount();
    posts = [];
    offline = false;
    status = () async => 200;
  });
  tearDown(() => account.dispose());

  Future<void> run(Future<void> Function() body) => http.runWithClient(
      body,
      () => MockClient((request) async {
            if (offline) throw http.ClientException('Offline');
            final cookie = request.headers['Cookie'];
            switch (request.url.path) {
              case '/users/login':
                final user = jsonDecode(request.body)['email'];
                return http.Response(
                    jsonEncode({
                      'result': {'jwtToken': user}
                    }),
                    200);
              case '/users/verify':
                return http.Response(
                    jsonEncode({
                      'user': {'email': cookie!.substring(5)}
                    }),
                    200);
              case '/lastfm':
                return http.Response('{}', 200);
              case '/history':
                posts.add(request);
                final code = await status();
                return http.Response(
                    jsonEncode({'success': code == 200}), code);
              default:
                throw StateError('Unexpected request');
            }
          }));

  Future<void> record(String id) => account.recordListen(
        eventId: id,
        title: 'Title',
        artist: 'Artist',
        startedAt: now,
        duration: 210,
        genres: ['Jazz'],
      );

  test(
      'offline restore queues once and replays after verified restart',
      () => run(() async {
            await account.login('alice', 'password');
            account.dispose();
            offline = true;
            account = OrchidAccount();
            await account.restore();
            expect(account.signedIn, isFalse);
            await record('offline_1');
            await record('offline_1');
            expect(posts, isEmpty);
            account.dispose();
            account = OrchidAccount();
            offline = false;
            await account.restore();
            await account.flushPendingListens();
            expect(jsonDecode(posts.single.body), {
              'eventId': 'offline_1',
              'title': 'Title',
              'artist': 'Artist',
              'startedAt': now,
              'duration': 210,
              'genres': ['Jazz'],
            });
            expect(account.listeningRevision.value, 1);
            await account.flushPendingListens();
            expect(posts, hasLength(1));
          }));

  test(
      'failed submission survives logout and cannot transfer to another user',
      () => run(() async {
            await account.login('alice', 'password');
            status = () async => 503;
            await record('failed_1');
            expect(account.listeningRevision.value, 0);
            await account.clearSavedSession();
            await record('unowned_1');
            status = () async => 200;
            await account.login('bob', 'password');
            await account.flushPendingListens();
            expect(posts, hasLength(1));
            await account.login('alice', 'password');
            await account.flushPendingListens();
            expect(posts, hasLength(2));
            expect(posts.last.body, posts.first.body);
            expect(posts.last.headers['Cookie'], 'auth=alice');
          }));

  test(
      'overlapping flushes coalesce and new listens survive an in-flight write',
      () => run(() async {
            await account.login('alice', 'password');
            final started = Completer<void>();
            final release = Completer<int>();
            status = () {
              if (!started.isCompleted) started.complete();
              return release.future;
            };
            final first = record('listen_1');
            await started.future;
            final others = [
              record('listen_1'),
              record('listen_2'),
              account.flushPendingListens()
            ];
            await Future<void>.delayed(Duration.zero);
            release.complete(200);
            await Future.wait([first, ...others]);
            expect(posts.map((r) => jsonDecode(r.body)['eventId']),
                ['listen_1', 'listen_2']);
            expect(account.listeningRevision.value, 1);
          }));

  test(
      'expired and permanently rejected events do not block later listens',
      () => run(() async {
            await account.login('alice', 'password');
            await account.recordListen(
                eventId: 'expired_1',
                title: 'Title',
                artist: 'Artist',
                startedAt: now - 8 * 86400);
            status = () async => posts.length == 1 ? 400 : 200;
            await record('invalid_1');
            await record('valid_11');
            expect(posts.map((r) => jsonDecode(r.body)['eventId']),
                ['invalid_1', 'valid_11']);
            expect(account.listeningRevision.value, 1);
          }));

  testWidgets(
      'retry timer verifies the remembered session after reconnect',
      (tester) => run(() async {
            await account.login('alice', 'password');
            account.dispose();
            account = OrchidAccount();
            offline = true;
            await account.restore();
            await record('reconnect_1');
            offline = false;
            await tester.pump(const Duration(minutes: 1));
            expect(account.signedIn, isTrue);
            expect(posts.single.headers['Cookie'], 'auth=alice');
            expect(account.listeningRevision.value, 1);
          }));

  test(
      'switching accounts during a flush stops the old batch',
      () => run(() async {
            await account.login('alice', 'password');
            final started = Completer<void>();
            final release = Completer<int>();
            status = () {
              if (!started.isCompleted) started.complete();
              return release.future;
            };
            final first = record('listen_1');
            await started.future;
            final second = record('listen_2');
            await Future<void>.delayed(Duration.zero);
            await account.login('bob', 'password');
            release.complete(200);
            await Future.wait([first, second]);
            expect(posts, hasLength(1));
            expect(account.listeningRevision.value, 0);
            await account.login('alice', 'password');
            await account.flushPendingListens();
            expect(posts.map((r) => r.headers['Cookie']),
                ['auth=alice', 'auth=alice']);
            expect(jsonDecode(posts.last.body)['eventId'], 'listen_2');
          }));

  test('queue evicts oldest entries at capacity', () async {
    final prefs = await SharedPreferences.getInstance();
    final queue = PendingListens(prefs, 'owner');
    for (var i = 0; i <= PendingListens.capacity; i++) {
      await queue.add({'eventId': 'listen_$i', 'startedAt': now});
    }
    final ids = <String>[];
    await queue.drain(
        canSend: () => true,
        send: (event) async {
          ids.add(event['eventId'] as String);
        });
    expect(ids, hasLength(PendingListens.capacity));
    expect(ids.first, 'listen_1');
    expect(ids.last, 'listen_${PendingListens.capacity}');
    expect(queue.isEmpty, isTrue);
  });
}
