import 'dart:math';
import 'dart:typed_data';

Uint8List leftOnlyTone() {
  const sampleRate = 44100;
  const frames = sampleRate * 4;
  final wav = ByteData(44 + frames * 4);
  void label(int offset, String text) =>
      wav.buffer.asUint8List().setAll(offset, text.codeUnits);
  label(0, 'RIFF');
  wav.setUint32(4, wav.lengthInBytes - 8, Endian.little);
  label(8, 'WAVEfmt ');
  wav.setUint32(16, 16, Endian.little);
  wav.setUint16(20, 1, Endian.little);
  wav.setUint16(22, 2, Endian.little);
  wav.setUint32(24, sampleRate, Endian.little);
  wav.setUint32(28, sampleRate * 4, Endian.little);
  wav.setUint16(32, 4, Endian.little);
  wav.setUint16(34, 16, Endian.little);
  label(36, 'data');
  wav.setUint32(40, wav.lengthInBytes - 44, Endian.little);
  for (var i = 0; i < frames; ++i) {
    wav.setInt16(44 + i * 4,
        (1024 * sin(2 * pi * 220 * i / sampleRate)).round(), Endian.little);
  }
  return wav.buffer.asUint8List();
}
