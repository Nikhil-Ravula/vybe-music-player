import 'dart:typed_data';

import 'package:vybe_music/features/visualizer/audio_data.dart';

/// Tracks falling spectrum peak-hold indicators and monotonic audio-modulated
/// phase accumulators without allocating per-frame objects.
class SpectrumPeakTracker {
  SpectrumPeakTracker() : peaks = Float64List(AudioFrameData.spectrumSize);

  final Float64List peaks;
  double phaseTime = 0.0;
  double tunnelPhase = 0.0;
  double discRotation = 0.0;

  void update(AudioFrameData frame, double dtSeconds, {required bool isPlaying}) {
    for (var i = 0; i < peaks.length; i++) {
      final val = frame.spectrum[i];
      if (val >= peaks[i]) {
        peaks[i] = val;
      } else {
        peaks[i] = (peaks[i] - dtSeconds * 0.65).clamp(0.0, 1.0);
      }
    }

    if (isPlaying) {
      final tempoFactor = 0.45 + frame.energy * 1.15 + frame.beatImpulse * 0.35;
      phaseTime += dtSeconds * tempoFactor;
      // Monotonic tunnel forward speed so depth never jumps backward
      tunnelPhase +=
          dtSeconds * (0.75 + frame.bass * 1.65 + frame.beatImpulse * 1.25);
      discRotation += dtSeconds * (0.35 + frame.energy * 0.9);
    }
  }

  void reset() {
    peaks.fillRange(0, peaks.length, 0.0);
  }
}
