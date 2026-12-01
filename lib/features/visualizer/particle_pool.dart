import 'dart:math' as math;

import 'package:vybe_music/features/visualizer/audio_data.dart';

/// Pre-allocated particle slot reused across frames to avoid GC churn.
class VybeParticle {
  double x = 0;
  double y = 0;
  double z = 1;
  double vx = 0;
  double vy = 0;
  double size = 2;
  double life = 0;
  double maxLife = 1;
  double hueMix = 0;
}

/// Object-pooled particle simulation supporting 3D Universe, Floating Ambience,
/// and Beat-Reactive Particle Explosions.
class ParticlePool {
  ParticlePool({this.capacity = 360})
      : particles = List.generate(capacity, (_) => VybeParticle(), growable: false) {
    _seedInitialState();
  }

  final int capacity;
  final List<VybeParticle> particles;
  final math.Random _rng = math.Random(42);
  int _burstCursor = 0;

  void _seedInitialState() {
    for (final p in particles) {
      _respawnStar(p, randomZ: true);
    }
  }

  void _respawnStar(VybeParticle p, {bool randomZ = false}) {
    p.x = (_rng.nextDouble() * 2.0 - 1.0) * 1.2;
    p.y = (_rng.nextDouble() * 2.0 - 1.0) * 1.2;
    p.z = randomZ ? (0.08 + _rng.nextDouble() * 0.92) : 1.0;
    p.vx = (_rng.nextDouble() - 0.5) * 0.15;
    p.vy = (_rng.nextDouble() - 0.5) * 0.15;
    p.size = 1.2 + _rng.nextDouble() * 2.6;
    p.life = _rng.nextDouble();
    p.maxLife = 1.0;
    p.hueMix = _rng.nextDouble();
  }

  void stepUniverse(
    double dt,
    AudioFrameData frame, {
    required int activeCount,
    required double intensity,
  }) {
    final count = activeCount.clamp(1, capacity);
    final speed = (0.12 + frame.energy * 0.85 + frame.beatImpulse * 0.95) * intensity;

    for (var i = 0; i < count; i++) {
      final p = particles[i];
      p.z -= dt * speed * (0.45 + p.hueMix * 0.65);
      p.x += p.vx * dt * frame.treble * 0.5;
      p.y += p.vy * dt * frame.treble * 0.5;

      if (p.z <= 0.04 || p.x.abs() > 1.6 || p.y.abs() > 1.6) {
        _respawnStar(p);
      }
    }
  }

  void stepFloating(
    double dt,
    AudioFrameData frame, {
    required int activeCount,
    required double intensity,
  }) {
    final count = activeCount.clamp(1, capacity);
    final drift = (0.06 + frame.mid * 0.42 + frame.treble * 0.35 + frame.beatImpulse * 0.22) *
        intensity;

    for (var i = 0; i < count; i++) {
      final p = particles[i];
      p.life += dt * (0.65 + frame.treble * 1.1);
      final angle = (p.hueMix * math.pi * 2.0) + math.sin(p.life * 0.8 + i * 0.17) * 1.35;
      p.x += math.cos(angle) * dt * drift * 0.55;
      p.y += (math.sin(angle) * 0.45 - 0.22) * dt * drift;

      if (p.y < -1.12 || p.y > 1.12 || p.x.abs() > 1.12) {
        p.x = (_rng.nextDouble() * 2.0 - 1.0);
        p.y = (_rng.nextDouble() * 2.0 - 1.0);
        p.size = 2.0 + _rng.nextDouble() * 4.2;
        p.hueMix = _rng.nextDouble();
      }
    }
  }

  void stepExplosions(
    double dt,
    AudioFrameData frame, {
    required int activeCount,
    required double intensity,
  }) {
    final count = activeCount.clamp(1, capacity);
    final beatTriggered = frame.consumeBeat();

    if (beatTriggered) {
      final burstSize = (34 + (frame.bass * 48 * intensity)).round().clamp(24, 96);
      for (var b = 0; b < burstSize; b++) {
        final p = particles[_burstCursor];
        _burstCursor = (_burstCursor + 1) % count;

        final angle = _rng.nextDouble() * math.pi * 2.0;
        final speed =
            (0.45 + _rng.nextDouble() * 1.15) * (0.7 + frame.bass * 0.85) * intensity;
        p.x = math.cos(angle) * 0.04;
        p.y = math.sin(angle) * 0.04;
        p.vx = math.cos(angle) * speed;
        p.vy = math.sin(angle) * speed;
        p.size = 2.4 + _rng.nextDouble() * 3.8;
        p.maxLife = 0.65 + _rng.nextDouble() * 0.55;
        p.life = p.maxLife;
        p.hueMix = _rng.nextDouble();
      }
    }

    for (var i = 0; i < count; i++) {
      final p = particles[i];
      if (p.life > 0) {
        p.x += p.vx * dt;
        p.y += p.vy * dt;
        p.vx *= 0.965;
        p.vy *= 0.965;
        p.life = (p.life - dt).clamp(0.0, p.maxLife);
      }
    }
  }
}
