import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../models/addon.dart';
import 'stream_quality.dart';

/// Miniaudio's queue accepts URLs, not Dart streams. Give each FLAC deck a
/// private loopback URL so the decoder's own request doubles as the header
/// check. Only the prefix may need buffering; never spool the song to disk.
class FlacPlaybackSource {
  final String location;
  final HttpServer? _server;
  final HttpClient? _client;
  FlacStreamInfo? _info;
  FlacStreamInfo? get info => _info;
  FlacPlaybackSource._(this.location, [this._server, this._client]);

  static Future<FlacPlaybackSource> prepare(StreamInfo stream,
      {required bool Function() cancelled}) async {
    final uri = Uri.tryParse(stream.url);
    if (cancelled() || uri == null || !isRemoteFlac(stream, uri)) {
      return FlacPlaybackSource._(stream.url);
    }
    final HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    } on SocketException {
      return FlacPlaybackSource._(stream.url);
    }
    final random = Random.secure();
    final token =
        base64Url.encode(List.generate(24, (_) => random.nextInt(256)));
    final path = '/$token.flac';
    final client = HttpClient()..autoUncompress = false;
    final source = FlacPlaybackSource._(
        'http://127.0.0.1:${server.port}$path', server, client);
    server.listen((request) => source._serve(request, path, uri));
    return source;
  }

  /// The engine reads a file's last bytes before it starts, after a full round
  /// trip for its first ones. Asking for both at once saves that second wait.
  static const _tailLength = 64 * 1024;
  Future<(int, Uint8List)?>? _tail;

  Future<(int, Uint8List)?> _fetchTail(Uri upstream) async {
    try {
      final request = await _client!.getUrl(upstream);
      request.headers
        ..set(HttpHeaders.acceptEncodingHeader, 'identity')
        ..set(HttpHeaders.rangeHeader, 'bytes=-$_tailLength');
      final response = await request.close();
      final range = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$').firstMatch(
          response.headers.value(HttpHeaders.contentRangeHeader) ?? '');
      final start = int.tryParse(range?[1] ?? '');
      final total = int.tryParse(range?[3] ?? '');
      if (response.statusCode != 206 || start == null || total == null ||
          total - start != _tailLength || range![2] != '${total - 1}') {
        await response.listen(null).cancel();
        return null;
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        bytes.add(chunk);
      }
      return bytes.length == _tailLength ? (start, bytes.takeBytes()) : null;
    } catch (_) {
      return null;
    }
  }

  /// Answers exactly the request that [_fetchTail] already made.
  Future<bool> _serveTail(String? range, HttpResponse output) async {
    final asked = RegExp(r'^bytes=(\d+)-(\d+)$').firstMatch(range ?? '');
    final start = int.tryParse(asked?[1] ?? '');
    final end = int.tryParse(asked?[2] ?? '');
    if (start == null || end == null || end - start + 1 != _tailLength) {
      return false;
    }
    final tail = await _tail?.timeout(const Duration(milliseconds: 800),
        onTimeout: () => null);
    if (tail == null || tail.$1 != start) return false;
    output.statusCode = HttpStatus.partialContent;
    output.headers
      ..contentType = ContentType('audio', 'flac')
      ..set(HttpHeaders.acceptRangesHeader, 'bytes')
      ..set(HttpHeaders.contentRangeHeader, 'bytes $start-$end/${end + 1}');
    output.contentLength = _tailLength;
    output.add(tail.$2);
    return true;
  }

  Future<void> _serve(HttpRequest request, String path, Uri upstream) async {
    final output = request.response;
    if (request.uri.path != path || request.method != 'GET') {
      output.statusCode = HttpStatus.notFound;
      await output.close();
      return;
    }
    try {
      final range = request.headers.value(HttpHeaders.rangeHeader);
      if (range == null || range.startsWith('bytes=0-')) {
        _tail ??= _fetchTail(upstream);
      } else if (await _serveTail(range, output)) {
        return;
      }
      // Never accept an upstream URL or forward arbitrary local headers.
      final remote = await _client!.getUrl(upstream);
      remote.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      if (range != null) remote.headers.set(HttpHeaders.rangeHeader, range);
      final response = await remote.close();
      output.statusCode = response.statusCode;
      final contentRange =
          response.headers.value(HttpHeaders.contentRangeHeader);
      if (contentRange != null) {
        output.headers.set(HttpHeaders.contentRangeHeader, contentRange);
      }
      if (response.statusCode != 200 && response.statusCode != 206) {
        await response.listen(null).cancel();
        return;
      }
      output.headers.contentType = ContentType('audio', 'flac');
      output.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      output.contentLength = response.contentLength;
      output.bufferOutput = false;
      final fromStart = response.statusCode == 200 ||
          contentRange?.startsWith('bytes 0-') == true;
      await output.addStream(fromStart ? _normalize(response) : response);
    } catch (_) {
      // Seeking, skipping or retiring a deck can close either socket.
      try {
        output.statusCode = HttpStatus.badGateway;
      } catch (_) {}
    } finally {
      try {
        await output.close();
      } catch (_) {}
    }
  }

  Stream<List<int>> _normalize(Stream<List<int>> stream) async* {
    const maxPrefix = 2 * 1024 * 1024;
    final prefix = BytesBuilder(copy: false);
    var checking = true;
    var needed = FlacStreamInfo.headerLength;
    await for (final chunk in stream) {
      if (!checking) {
        yield chunk;
        continue;
      }
      prefix.add(chunk);
      if (prefix.length < needed) continue;
      final bytes = prefix.takeBytes();
      _info = FlacStreamInfo.fromHeader(bytes);
      if (_info?.possibleShortFinalBlock == true) {
        // Skip metadata, including cover art. Never scan it for sync bytes.
        var offset = 4;
        var last = false;
        for (var i = 0; !last && i < 128 && offset + 4 <= bytes.length; i++) {
          last = bytes[offset] & 0x80 != 0;
          final size = bytes[offset + 1] << 16 |
              bytes[offset + 2] << 8 |
              bytes[offset + 3];
          offset += 4 + size;
        }
        needed = offset + (last ? 7 : 4);
        if (needed <= maxPrefix && bytes.length < needed) {
          prefix.add(bytes);
          continue;
        }
        if (last && bytes.length >= needed && _isFixedFrame(bytes, offset)) {
          bytes[8] = bytes[10];
          bytes[9] = bytes[11];
        }
      }
      checking = false;
      yield bytes;
    }
    if (prefix.isNotEmpty) yield prefix.takeBytes();
  }

  static bool _isFixedFrame(Uint8List data, int offset) {
    final frame = Uint8List.sublistView(data, offset);
    if (frame[0] != 0xff || frame[1] != 0xf8 || frame[4] != 0) return false;
    final samples = switch (frame[2] >> 4) {
      1 => 192,
      final n when n >= 2 && n <= 5 => 576 << (n - 2),
      6 => frame[5] + 1,
      7 => (frame[5] << 8 | frame[6]) + 1,
      final n when n >= 8 => 256 << (n - 8),
      _ => 0,
    };
    return samples == (data[10] << 8 | data[11]);
  }

  Future<void> dispose() async {
    _client?.close(force: true);
    await _server?.close(force: true);
  }
}
