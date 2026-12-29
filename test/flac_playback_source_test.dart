import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:orchid/models/addon.dart';
import 'package:orchid/services/flac_playback_source.dart';

// Synthetic STREAMINFO: 4096-sample blocks, 428-sample final frame.
List<int> fixture({int strategy = 0xf8, int min = 428}) => [
      0x66, 0x4c, 0x61, 0x43, 0, 0, 0, 34,
      min >> 8, min & 255, 0x10, 0, ...List.filled(6, 0),
      0x0a, 0xc4, 0x42, 0xf0, 0, 0, 0x21, 0xac, ...List.filled(16, 0),
      // Embedded picture containing a false frame sync.
      0x86, 0, 0, 7, 0xff, 0xf8, 0xc9, 0x18, 0, 1, 2,
      0xff, strategy, 0xc9, 0x18, 0, 3, 4,
    ];

void main() {
  late HttpServer server;
  late List<int> bytes;
  late FlacPlaybackSource source;
  late Uri url;
  late Completer<void> release;
  var requests = 0, tails = 0;
  setUp(() async {
    requests = tails = 0;
    release = Completer<void>();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final stream = StreamInfo(
        url: 'http://127.0.0.1:${server.port}/track', format: 'flac');
    server.listen((request) async {
      final out = request.response;
      if (request.headers.value('range') == 'bytes=-65536') {
        tails++;
        if (bytes.length < 65536) {
          out.statusCode = 416;
        } else {
          final start = bytes.length - 65536;
          out.statusCode = 206;
          out.headers.set('Content-Range',
              'bytes $start-${bytes.length - 1}/${bytes.length}');
          out.add(bytes.sublist(start));
        }
        await out.close();
        return;
      }
      requests++;
      if (request.headers.value('range') == 'bytes=42-') {
        out.statusCode = 206;
        out.headers.set(
            'Content-Range', 'bytes 42-${bytes.length - 1}/${bytes.length}');
        out.add(bytes.sublist(42));
      } else {
        out.contentLength = bytes.length + 1;
        out.add(bytes.sublist(0, 19));
        await out.flush();
        out.add(bytes.sublist(19));
        await out.flush();
        await release.future;
        out.add([8]);
      }
      await out.close();
    });
    source = await FlacPlaybackSource.prepare(stream, cancelled: () => false);
    url = Uri.parse(source.location);
  });
  tearDown(() async {
    if (!release.isCompleted) release.complete();
    await source.dispose();
    await server.close(force: true);
  });

  test('corrects only the minimum block field before the download completes',
      () async {
    bytes = [...fixture(), ...List.filled(128 * 1024, 0)];
    final client = http.Client();
    addTearDown(client.close);
    final response = await client
        .send(http.Request('GET', url))
        .timeout(const Duration(seconds: 2));
    final first = Completer<void>();
    final received = <int>[];
    final done = response.stream.forEach((chunk) {
      received.addAll(chunk);
      if (received.length >= fixture().length && !first.isCompleted) {
        first.complete();
      }
    });
    await first.future.timeout(const Duration(seconds: 2));
    expect(received.take(fixture().length), fixture(min: 4096));
    expect(source.info?.sampleRate, 44100);
    release.complete();
    await done;
    expect(received, [...fixture(min: 4096), ...List.filled(128 * 1024, 0), 8]);
    expect(requests, 1);
  });

  test('a variable-block frame is never rewritten, even after a picture',
      () async {
    bytes = fixture(strategy: 0xf9);
    release.complete();
    expect((await http.get(url)).bodyBytes, [...bytes, 8]);
  });

  test('valid streams need no header request and preserve seeking', () async {
    bytes = fixture(min: 4096);
    release.complete();
    expect((await http.get(url)).bodyBytes, [...bytes, 8]);
    expect(requests, 1);
    final seek = await http.get(url, headers: {'Range': 'bytes=42-'});
    expect(seek.statusCode, 206);
    expect(seek.bodyBytes, bytes.sublist(42));
    expect(requests, 2);
  });

  test('the end of the file is fetched along with its start', () async {
    bytes = [...fixture(), ...List.generate(128 * 1024, (i) => i % 251)];
    release.complete();
    await http.get(url);
    final start = bytes.length - 65536;
    final end = await http.get(url,
        headers: {'Range': 'bytes=$start-${bytes.length - 1}'});
    expect(end.statusCode, 206);
    expect(end.headers['content-range'],
        'bytes $start-${bytes.length - 1}/${bytes.length}');
    expect(end.bodyBytes, bytes.sublist(start));
    expect((requests, tails), (1, 1));
  });

  test('unrecognized paths never contact the source', () async {
    expect((await http.get(url.replace(path: '/other'))).statusCode, 404);
    expect((requests, tails), (0, 0));
  });
}
