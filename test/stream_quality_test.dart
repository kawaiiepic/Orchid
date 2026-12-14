import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:orchid/models/addon.dart';
import 'package:orchid/services/stream_quality.dart';

List<int> flacHeader(int rate, int depth) => List<int>.filled(42, 0)
  ..setAll(0, [0x66, 0x4c, 0x61, 0x43, 0x80, 0, 0, 34])
  ..setAll(18, [
    rate >> 12,
    (rate >> 4) & 0xff,
    ((rate & 0xf) << 4) | 2 | ((depth - 1) >> 4),
    ((depth - 1) & 0xf) << 4
  ]);

void main() {
  test('verified FLAC info overrides add-on quality claims', () async {
    final stream = StreamInfo.fromJson({
      'url': 'https://example.test/media',
      'format': 'flac',
      'quality': 'lossless',
      'sampleRate': 96000,
      'bitDepth': '24',
    });
    final client = MockClient((request) async {
      expect(request.headers['range'], 'bytes=0-41');
      return http.Response.bytes(flacHeader(44100, 16), 206,
          headers: {'content-range': 'bytes 0-41/102400'});
    });
    addTearDown(client.close);
    expect(
        streamQualityLabel(stream, null), 'FLAC · 24-bit · 96 kHz (reported)');
    final verified = await verifyFlacStream(stream, client: client);
    expect(verified, isNotNull);
    expect(streamQualityLabel(stream, verified), 'FLAC · 16-bit / 44.1 kHz');
  });

  test('partial or unrecognized headers do not claim verification', () async {
    const stream =
        StreamInfo(url: 'https://example.test/track.flac', quality: 'LOSSLESS');
    final truncated = MockClient((_) async =>
        http.Response.bytes(flacHeader(48000, 24).sublist(0, 21), 200));
    addTearDown(truncated.close);
    expect(await verifyFlacStream(stream, client: truncated), isNull);
    expect(streamQualityLabel(stream, null), 'Lossless (reported)');
    expect(FlacStreamInfo.fromHeader(List<int>.filled(42, 0)), isNull);
    expect(
        streamQualityLabel(
            const StreamInfo(url: '', quality: 'preview', format: 'm4a'), null),
        'Preview');
  });
}
