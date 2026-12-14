import 'package:flutter_test/flutter_test.dart';
import 'package:orchid/services/lyric_beat_pulse.dart';

void main() {
  test('pulses at changing beat intervals and ignores a double hit', () {
    final pulse = LyricBeatPulse();
    const beats = [10, 25, 35, 45]; // 120 BPM, then 180 BPM at a 30 Hz cadence.
    for (var frame = 0; frame <= 51; frame++) {
      final time = frame / 30;
      final isBeat = beats.contains(frame);
      pulse.sample(time, isBeat || frame == 12 ? 0.35 : 0.04);
      final strength = pulse.strengthAt(time);
      if (isBeat) expect(strength, 1, reason: 'beat at frame $frame');
      if (frame == 12) expect(strength, lessThan(0.6));
      if (frame < 10 || frame == 24 || frame == 34) expect(strength, 0);
    }
    pulse.reset();
    expect(pulse.strengthAt(51 / 30), 0);
  });

  test('quiet changes and an isolated first frame do not pulse', () {
    final pulse = LyricBeatPulse();
    pulse.sample(0, 0.8);
    expect(pulse.strengthAt(0), 0);
    pulse.sample(0.04, 0.001);
    pulse.sample(0.08, 0.02);
    expect(pulse.strengthAt(0.08), 0);
    pulse.sample(2, 0.8);
    expect(pulse.strengthAt(2), 0);
  });
}
