import 'dart:typed_data';

/// Pre-allocated audio analysis telemetry updated in place from native PCM/FFT frames.
/// Zero heap allocations per frame.
class AudioFrameData {
  AudioFrameData()
      : spectrum = Float64List(spectrumSize),
        waveform = Float64List(waveformSize);

  static const int spectrumSize = 64;
  static const int waveformSize = 64;
  static const int expectedLength = 6 + spectrumSize + waveformSize; // 134

  double bass = 0.0; // ~20-250 Hz
  double mid = 0.0; // ~250 Hz-4 kHz
  double treble = 0.0; // ~4-20 kHz
  double energy = 0.0; // Overall RMS + spectral energy
  double beatImpulse = 0.0; // Decaying peak on rhythmic beat
  int beatSequence = 0; // Monotonic beat counter (immune to frame drops/120Hz)
  int _lastConsumedBeatSeq = 0;

  final Float64List spectrum;
  final Float64List waveform;

  /// Returns true once per newly detected native beat event.
  bool consumeBeat() {
    if (beatSequence > _lastConsumedBeatSeq) {
      _lastConsumedBeatSeq = beatSequence;
      return true;
    }
    if (beatSequence < _lastConsumedBeatSeq) {
      _lastConsumedBeatSeq = beatSequence;
    }
    return false;
  }

  void updateFromRaw(Float64List raw, {double intensity = 1.0}) {
    if (raw.length < expectedLength) return;
    final scale = intensity.clamp(0.2, 1.4);

    bass = (raw[0] * scale).clamp(0.0, 1.0);
    mid = (raw[1] * scale).clamp(0.0, 1.0);
    treble = (raw[2] * scale).clamp(0.0, 1.0);
    energy = (raw[3] * scale).clamp(0.0, 1.0);
    beatImpulse = (raw[4] * scale).clamp(0.0, 1.0);
    final seq = raw[5].round();
    if (seq >= 0) {
      beatSequence = seq;
    }

    for (var i = 0; i < spectrumSize; i++) {
      spectrum[i] = (raw[6 + i] * scale).clamp(0.0, 1.0);
    }
    for (var i = 0; i < waveformSize; i++) {
      waveform[i] = (raw[6 + spectrumSize + i] * scale).clamp(-1.0, 1.0);
    }
  }

  void decayToZero() {
    bass *= 0.85;
    mid *= 0.85;
    treble *= 0.85;
    energy *= 0.85;
    beatImpulse *= 0.80;
    if (bass < 0.005) bass = 0.0;
    if (mid < 0.005) mid = 0.0;
    if (treble < 0.005) treble = 0.0;
    if (energy < 0.005) energy = 0.0;
    if (beatImpulse < 0.005) beatImpulse = 0.0;

    for (var i = 0; i < spectrumSize; i++) {
      spectrum[i] *= 0.85;
      if (spectrum[i] < 0.005) spectrum[i] = 0.0;
    }
    for (var i = 0; i < waveformSize; i++) {
      waveform[i] *= 0.78;
      if (waveform[i].abs() < 0.005) waveform[i] = 0.0;
    }
  }
}
