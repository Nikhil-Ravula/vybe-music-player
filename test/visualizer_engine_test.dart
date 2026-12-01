import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vybe_music/features/visualizer/audio_data.dart';
import 'package:vybe_music/features/visualizer/beat_detector.dart';
import 'package:vybe_music/features/visualizer/particle_pool.dart';
import 'package:vybe_music/features/visualizer/visualizer_controller.dart';

void main() {
  group('Visualizer Audio Data & Simulation', () {
    test('VisualizerStyle defines active modes cleanly', () {
      expect(VisualizerStyle.values.length, 9);
      expect(
        VisualizerStyle.values.contains(VisualizerStyle.tunnel3d),
        isTrue,
      );
      expect(
        VisualizerStyle.values.contains(VisualizerStyle.beatParticleExplosions),
        isTrue,
      );
    });

    test('AudioFrameData parses raw 134-double frame and consumes beats once',
        () {
      final data = AudioFrameData();
      final raw = Float64List(AudioFrameData.expectedLength);
      raw[0] = 0.8; // bass
      raw[1] = 0.5; // mid
      raw[2] = 0.4; // treble
      raw[3] = 0.65; // energy
      raw[4] = 1.0; // beatImpulse
      raw[5] = 1.0; // beatSequence = 1
      raw[6] = 0.9; // bin 0
      raw[6 + AudioFrameData.spectrumSize] = -0.75; // waveform 0

      data.updateFromRaw(raw, intensity: 1.0);
      expect(data.bass, closeTo(0.8, 1e-6));
      expect(data.mid, closeTo(0.5, 1e-6));
      expect(data.treble, closeTo(0.4, 1e-6));
      expect(data.consumeBeat(), isTrue);
      // Same beatSequence should not fire twice on 120Hz displays.
      expect(data.consumeBeat(), isFalse);
      expect(data.spectrum[0], closeTo(0.9, 1e-6));
      expect(data.waveform[0], closeTo(-0.75, 1e-6));

      data.decayToZero();
      expect(data.bass, lessThan(0.8));
    });

    test('SpectrumPeakTracker advances monotonic tunnelPhase without jumps',
        () {
      final frame = AudioFrameData()
        ..bass = 0.7
        ..energy = 0.6;
      frame.spectrum[3] = 0.85;
      final tracker = SpectrumPeakTracker();

      tracker.update(frame, 0.016, isPlaying: true);
      final p1 = tracker.tunnelPhase;
      expect(p1, greaterThan(0.0));

      frame.bass = 0.2;
      tracker.update(frame, 0.016, isPlaying: true);
      expect(tracker.tunnelPhase, greaterThan(p1));
    });

    test('ParticlePool spawns beat bursts once per beatSequence', () {
      final pool = ParticlePool(capacity: 120);
      final frame = AudioFrameData()
        ..bass = 0.9
        ..mid = 0.6
        ..treble = 0.7
        ..energy = 0.8
        ..beatImpulse = 1.0
        ..beatSequence = 1;

      pool.stepExplosions(0.016, frame, activeCount: 100, intensity: 1.0);
      final aliveAfterBeat =
          pool.particles.take(100).where((p) => p.life > 0).length;
      expect(aliveAfterBeat, greaterThan(0));

      pool.stepUniverse(0.016, frame, activeCount: 100, intensity: 1.0);
      pool.stepFloating(0.016, frame, activeCount: 100, intensity: 1.0);
    });
  });
}
