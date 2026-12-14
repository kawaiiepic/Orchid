import 'package:http/http.dart' as http;

import '../models/addon.dart';

/// Source encoding, not the system audio output or its resampling settings.
class FlacStreamInfo {
  final int bitDepth;
  final int sampleRate;
  const FlacStreamInfo(this.bitDepth, this.sampleRate);

  static const headerLength = 42;

  static FlacStreamInfo? fromHeader(List<int> bytes) {
    if (bytes.length < headerLength ||
        bytes[0] != 0x66 ||
        bytes[1] != 0x4C ||
        bytes[2] != 0x61 ||
        bytes[3] != 0x43 ||
        (bytes[4] & 0x7F) != 0 ||
        bytes[5] != 0 ||
        bytes[6] != 0 ||
        bytes[7] != 34) {
      return null;
    }
    // FLAC STREAMINFO: 20-bit sample rate, 3-bit channels, 5-bit depth - 1.
    final rate = (bytes[18] << 12) | (bytes[19] << 4) | (bytes[20] >> 4);
    final bits = (((bytes[20] & 1) << 4) | (bytes[21] >> 4)) + 1;
    if (rate < 1000 || rate > 768000 || bits < 4) return null;
    return FlacStreamInfo(bits, rate);
  }
}

/// Read only the FLAC header. Never block playback or log the stream URL.
Future<FlacStreamInfo?> verifyFlacStream(StreamInfo stream,
    {http.Client? client}) async {
  final uri = Uri.tryParse(stream.url);
  if (uri == null ||
      !const ['https', 'http'].contains(uri.scheme) ||
      uri.host.isEmpty ||
      !(stream.codec?.trim().toLowerCase() == 'flac' ||
          stream.format?.trim().toLowerCase() == 'flac' ||
          uri.path.toLowerCase().endsWith('.flac'))) {
    return null;
  }

  final transport = client ?? http.Client();
  try {
    return await _readFlacHeader(transport, uri)
        .timeout(const Duration(seconds: 4));
  } catch (_) {
    return null;
  } finally {
    if (client == null) transport.close();
  }
}

Future<FlacStreamInfo?> _readFlacHeader(http.Client client, Uri uri) async {
  final request = http.Request('GET', uri)
    ..headers['Range'] = 'bytes=0-${FlacStreamInfo.headerLength - 1}';
  final response = await client.send(request);
  final usable = response.statusCode == 200 ||
      (response.statusCode == 206 &&
          (response.headers['content-range']?.startsWith('bytes 0-') ?? false));
  final bytes = <int>[];
  await for (final chunk in response.stream) {
    if (!usable) return null;
    bytes.addAll(chunk.take(FlacStreamInfo.headerLength - bytes.length));
    if (bytes.length == FlacStreamInfo.headerLength) {
      return FlacStreamInfo.fromHeader(bytes);
    }
  }
  return null;
}

String? streamQualityLabel(StreamInfo? stream, FlacStreamInfo? verified) {
  if (verified != null) {
    return 'FLAC · ${verified.bitDepth}-bit / ${_khz(verified.sampleRate)}';
  }
  if (stream == null) return null;
  if (stream.quality?.toLowerCase() == 'preview') return 'Preview';
  final codec = _reportedCodec(stream.codec) ?? _reportedCodec(stream.format);
  final details = [
    if (codec != null) codec,
    if (stream.bitDepth != null) '${stream.bitDepth}-bit',
    if (stream.sampleRate != null) _khz(stream.sampleRate!),
  ];
  if (details.isNotEmpty) return '${details.join(' · ')} (reported)';
  final quality =
      stream.quality?.trim().toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (quality?.contains('lossless') == true) return 'Lossless (reported)';
  return null;
}

String? _reportedCodec(String? raw) {
  final codec = raw?.trim().toUpperCase();
  const known = {
    'AAC',
    'ALAC',
    'FLAC',
    'MP3',
    'M4A',
    'OGG',
    'OPUS',
    'VORBIS',
    'WAV',
    'PCM',
    'AIFF',
    'WAVPACK',
    'DSD'
  };
  return known.contains(codec) ? codec : null;
}

String _khz(int hertz) {
  final value =
      (hertz / 1000).toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  return '$value kHz';
}
