import 'dart:math' as math;

/// Detects sharp rises in low-frequency energy from the local audio engine.
/// This follows audible onsets rather than assuming a fixed BPM for a track.
class LyricBeatPulse {
  double? _previousEnergy;
  double _riseAverage = 0;
  double? _lastBeat;
  double? _lastFrame;

  void reset() {
    _previousEnergy = null;
    _riseAverage = 0;
    _lastBeat = null;
    _lastFrame = null;
  }

  void sample(double time, double energy) {
    if (!time.isFinite || !energy.isFinite) return;
    final lastFrame = _lastFrame;
    if (lastFrame != null && (time < lastFrame || time - lastFrame > 0.3)) {
      reset();
    }
    _lastFrame = time;
    final previous = _previousEnergy;
    _previousEnergy = energy;
    if (previous == null) return;

    final rise = math.max(0.0, energy - previous);
    final lastBeat = _lastBeat;
    // Ignore quiet fluctuations and don't trigger twice on a single drum hit.
    if (rise > math.max(0.015, _riseAverage * 2.6) &&
        energy > 0.025 &&
        (lastBeat == null || time - lastBeat >= 0.23)) {
      _lastBeat = time;
    }
    _riseAverage += (rise - _riseAverage) * 0.12;
  }

  double strengthAt(double time) {
    final beat = _lastBeat;
    if (beat == null) return 0;
    final age = time - beat;
    if (age < 0 || age >= 0.23) return 0;
    final envelope = 1 - age / 0.23;
    return envelope * envelope;
  }
}
