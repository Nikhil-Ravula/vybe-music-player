import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/features/visualizer/visualizer_controller.dart';

/// Shared palette passed into visualizers so custom color overrides or
/// app accent themes apply seamlessly without allocations.
class VisualizerPalette {
  const VisualizerPalette({
    required this.primary,
    required this.secondary,
    required this.tertiary,
  });

  final Color primary;
  final Color secondary;
  final Color tertiary;
}

/// 1. 3D Circular Spectrum with perspective tilt, depth shadow bars, and bass core.
class CircularSpectrum3DPainter extends CustomPainter {
  CircularSpectrum3DPainter({
    required this.engine,
    required this.palette,
  }) : super(repaint: engine);

  final VisualizerEngine engine;
  final VisualizerPalette palette;

  final Paint _barPaint = Paint()..strokeCap = StrokeCap.round;
  final Paint _glowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;
  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = engine.frame;
    final t = engine.tracker.phaseTime;
    final center = Offset(size.width / 2, size.height / 2);
    final minDim = math.min(size.width, size.height);
    final baseRadius = minDim * (0.21 + frame.bass * 0.045 + frame.beatImpulse * 0.025);
    const count = 64;

    // Perspective 3D vertical compression oscillating gently with midrange
    final tiltY = 0.72 + math.sin(t * 0.55) * 0.12 + frame.mid * 0.08;

    // Inner bass core aura
    _fillPaint.color = palette.primary.withValues(alpha: 0.10 + frame.beatImpulse * 0.18);
    canvas.drawOval(
      Rect.fromCenter(
        center: center,
        width: baseRadius * 2.1,
        height: baseRadius * 2.1 * tiltY,
      ),
      _fillPaint,
    );

    // Depth shadow ring + active 3D bars
    for (var layer = 0; layer < 2; layer++) {
      final isBackShadow = layer == 0;
      final zOffsetY = isBackShadow ? 14.0 + frame.bass * 10.0 : 0.0;
      final alphaScale = isBackShadow ? 0.25 : 1.0;

      for (var i = 0; i < count; i++) {
        final angle = (i / count) * math.pi * 2.0 + t * 0.25;
        final mag = frame.spectrum[i];
        final barLen = minDim * (0.03 + mag * 0.23);

        final cosA = math.cos(angle);
        final sinA = math.sin(angle);
        final depthScale = 0.85 + 0.15 * sinA;

        final x1 = center.dx + cosA * baseRadius;
        final y1 = center.dy + sinA * baseRadius * tiltY + zOffsetY;
        final x2 = center.dx + cosA * (baseRadius + barLen * depthScale);
        final y2 = center.dy + sinA * (baseRadius + barLen * depthScale) * tiltY + zOffsetY;

        final mixT = i / count;
        final color = Color.lerp(
          Color.lerp(palette.primary, palette.secondary, mixT),
          palette.tertiary,
          frame.treble * 0.45,
        )!;

        _barPaint
          ..color = color.withValues(alpha: ((0.55 + mag * 0.45) * alphaScale).clamp(0.0, 1.0))
          ..strokeWidth = (isBackShadow ? 4.2 : 3.0) * depthScale;

        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), _barPaint);
      }
    }

    _glowPaint.color = palette.primary.withValues(alpha: 0.55 + frame.beatImpulse * 0.35);
    canvas.drawOval(
      Rect.fromCenter(
        center: center,
        width: baseRadius * 1.92,
        height: baseRadius * 1.92 * tiltY,
      ),
      _glowPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CircularSpectrum3DPainter oldDelegate) =>
      oldDelegate.palette != palette || oldDelegate.engine != engine;
}

/// 2. Circular Bass-Reactive Rings expanding & pulsing on bass + rhythmic beats.
class CircularBassRingsPainter extends CustomPainter {
  CircularBassRingsPainter({
    required this.engine,
    required this.palette,
  }) : super(repaint: engine);

  final VisualizerEngine engine;
  final VisualizerPalette palette;

  final Paint _ringPaint = Paint()..style = PaintingStyle.stroke;
  final Path _harmonicPath = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final frame = engine.frame;
    final t = engine.tracker.phaseTime;
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = math.min(size.width, size.height) * 0.44;

    const ringCount = 7;
    for (var i = 0; i < ringCount; i++) {
      final norm = (i + 1) / ringCount;
      final bandEnergy = i < 3
          ? frame.bass
          : (i < 5 ? frame.mid : frame.treble);
      final pulse = (bandEnergy * 0.22 + frame.beatImpulse * 0.12) * norm;
      final radius = maxR * (0.16 + norm * 0.72 + pulse);

      final color = i % 3 == 0
          ? palette.primary
          : (i % 3 == 1 ? palette.secondary : palette.tertiary);

      _ringPaint
        ..color = color.withValues(alpha: (0.28 + bandEnergy * 0.65).clamp(0.0, 1.0))
        ..strokeWidth = 1.6 + (1.0 - norm) * 2.5 + frame.beatImpulse * 2.2;

      canvas.drawCircle(center, radius, _ringPaint);
    }

    // Harmonic inner wave loop driven by spectrum bins
    _harmonicPath.reset();
    const pts = 64;
    final innerR = maxR * (0.24 + frame.bass * 0.08);
    for (var i = 0; i <= pts; i++) {
      final idx = i % pts;
      final angle = (idx / pts) * math.pi * 2.0 + t * 0.4;
      final disp = frame.spectrum[idx] * maxR * 0.16;
      final r = innerR + disp;
      final pt = Offset(
        center.dx + math.cos(angle) * r,
        center.dy + math.sin(angle) * r,
      );
      if (i == 0) {
        _harmonicPath.moveTo(pt.dx, pt.dy);
      } else {
        _harmonicPath.lineTo(pt.dx, pt.dy);
      }
    }
    _harmonicPath.close();

    _ringPaint
      ..color = palette.primary.withValues(alpha: 0.85)
      ..strokeWidth = 2.4;
    canvas.drawPath(_harmonicPath, _ringPaint);
  }

  @override
  bool shouldRepaint(covariant CircularBassRingsPainter oldDelegate) =>
      oldDelegate.palette != palette || oldDelegate.engine != engine;
}

/// 3. Particle Universe (3D starfield propelled by beat & energy, treble sparkles).
class ParticleUniversePainter extends CustomPainter {
  ParticleUniversePainter({
    required this.engine,
    required this.palette,
  }) : super(repaint: engine);

  final VisualizerEngine engine;
  final VisualizerPalette palette;

  final Paint _starPaint = Paint()..strokeCap = StrokeCap.round;
  final Paint _corePaint = Paint()..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = engine.frame;
    final center = Offset(size.width / 2, size.height / 2);
    final halfW = size.width * 0.52;
    final halfH = size.height * 0.52;
    final count = engine.activeParticleCount;

    // Central nebula glow driven by bass
    _corePaint.color = palette.secondary.withValues(
      alpha: 0.08 + frame.bass * 0.16 + frame.beatImpulse * 0.12,
    );
    canvas.drawCircle(
      center,
      math.min(size.width, size.height) * (0.18 + frame.bass * 0.12),
      _corePaint,
    );

    final streakScale = 0.04 + frame.energy * 0.10 + frame.beatImpulse * 0.12;
    for (var i = 0; i < count; i++) {
      final p = engine.particles.particles[i];
      final invZ = 1.0 / p.z.clamp(0.05, 1.0);
      final sx = center.dx + p.x * halfW * invZ;
      final sy = center.dy + p.y * halfH * invZ;
      if (sx < -20 || sx > size.width + 20 || sy < -20 || sy > size.height + 20) {
        continue;
      }

      final prevInvZ = 1.0 / (p.z + streakScale).clamp(0.05, 1.5);
      final px = center.dx + p.x * halfW * prevInvZ;
      final py = center.dy + p.y * halfH * prevInvZ;

      final color = Color.lerp(palette.primary, palette.tertiary, p.hueMix)!;
      final alpha = ((1.0 - p.z) * (0.55 + frame.treble * 0.45)).clamp(0.1, 1.0);

      _starPaint
        ..color = color.withValues(alpha: alpha)
        ..strokeWidth = (p.size * invZ * 0.35).clamp(1.0, 5.5);

      canvas.drawLine(Offset(px, py), Offset(sx, sy), _starPaint);
    }
  }

  @override
  bool shouldRepaint(covariant ParticleUniversePainter oldDelegate) =>
      oldDelegate.palette != palette || oldDelegate.engine != engine;
}

/// 4. Floating Particle Effects reacting to midrange melody, treble shimmer,
/// and subtle constellation filaments when energy rises.
class FloatingParticlesPainter extends CustomPainter {
  FloatingParticlesPainter({
    required this.engine,
    required this.palette,
  }) : super(repaint: engine);

  final VisualizerEngine engine;
  final VisualizerPalette palette;

  final Paint _dotPaint = Paint()..style = PaintingStyle.fill;
  final Paint _haloPaint = Paint()..style = PaintingStyle.fill;
  final Paint _linkPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = engine.frame;
    final count = (engine.activeParticleCount * 0.55).round();
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;

    // Gentle ambient bass core glow
    _haloPaint.color = palette.secondary.withValues(
      alpha: 0.06 + frame.bass * 0.14 + frame.beatImpulse * 0.10,
    );
    canvas.drawCircle(
      Offset(cx, cy),
      math.min(cx, cy) * (0.35 + frame.bass * 0.25),
      _haloPaint,
    );

    final maxLinkDistSq = math.pow(72.0 + frame.mid * 52.0, 2).toDouble();
    final drawLinks = !engine.batterySaving && (frame.mid > 0.12 || frame.treble > 0.12);

    for (var i = 0; i < count; i++) {
      final p = engine.particles.particles[i];
      final px = cx + p.x * cx * 0.96;
      final py = cy + p.y * cy * 0.96;
      final radius = p.size * (0.85 + frame.mid * 0.75 + frame.treble * 0.65);
      final color = Color.lerp(palette.primary, palette.tertiary, p.hueMix)!;

      if (drawLinks && i < count - 1) {
        final limit = math.min(count, i + 6);
        for (var j = i + 1; j < limit; j++) {
          final q = engine.particles.particles[j];
          final qx = cx + q.x * cx * 0.96;
          final qy = cy + q.y * cy * 0.96;
          final dx = px - qx;
          final dy = py - qy;
          final distSq = dx * dx + dy * dy;
          if (distSq < maxLinkDistSq) {
            final fade = 1.0 - (distSq / maxLinkDistSq);
            _linkPaint.color =
                palette.primary.withValues(alpha: fade * (0.12 + frame.mid * 0.28));
            canvas.drawLine(Offset(px, py), Offset(qx, qy), _linkPaint);
          }
        }
      }

      if (!engine.batterySaving) {
        _haloPaint.color = color.withValues(alpha: 0.16 + frame.treble * 0.24);
        canvas.drawCircle(Offset(px, py), radius * 2.5, _haloPaint);
      }

      _dotPaint.color = color.withValues(alpha: 0.50 + frame.treble * 0.48);
      canvas.drawCircle(Offset(px, py), radius, _dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant FloatingParticlesPainter oldDelegate) =>
      oldDelegate.palette != palette || oldDelegate.engine != engine;
}

/// 6. Frequency Spectrum Bars with mirrored reflection and gravity peak caps.
class FrequencyBarsPainter extends CustomPainter {
  FrequencyBarsPainter({
    required this.engine,
    required this.palette,
  }) : super(repaint: engine);

  final VisualizerEngine engine;
  final VisualizerPalette palette;

  final Paint _barPaint = Paint()..style = PaintingStyle.fill;
  final Paint _capPaint = Paint()..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = engine.frame;
    final peaks = engine.tracker.peaks;
    const barCount = 48;
    final paddingX = 20.0;
    final usableW = size.width - paddingX * 2;
    final slotW = usableW / barCount;
    final barW = (slotW * 0.68).clamp(2.5, 14.0);
    final baseY = size.height * 0.66;
    final maxBarH = size.height * 0.44;

    for (var i = 0; i < barCount; i++) {
      final binIdx = (i * 64 / barCount).floor().clamp(0, 63);
      final mag = frame.spectrum[binIdx];
      final peak = peaks[binIdx];
      final x = paddingX + i * slotW + (slotW - barW) * 0.5;
      final h = (4.0 + mag * maxBarH).clamp(4.0, maxBarH);

      final color = Color.lerp(palette.primary, palette.secondary, i / barCount)!;

      // Upper main neon bar
      _barPaint.color = color.withValues(alpha: 0.72 + mag * 0.28);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, baseY - h, barW, h),
          const Radius.circular(4),
        ),
        _barPaint,
      );

      // Subtle floor reflection
      _barPaint.color = color.withValues(alpha: 0.16);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, baseY + 4, barW, h * 0.32),
          const Radius.circular(4),
        ),
        _barPaint,
      );

      // Gravity peak cap
      final peakY = baseY - (6.0 + peak * maxBarH);
      _capPaint.color = palette.tertiary.withValues(alpha: 0.92);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, peakY, barW, 3.0),
          const Radius.circular(2),
        ),
        _capPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant FrequencyBarsPainter oldDelegate) =>
      oldDelegate.palette != palette || oldDelegate.engine != engine;
}

/// Beat-Reactive Particle Explosions triggered on monotonic native beat events.
class BeatExplosionPainter extends CustomPainter {
  BeatExplosionPainter({
    required this.engine,
    required this.palette,
  }) : super(repaint: engine);

  final VisualizerEngine engine;
  final VisualizerPalette palette;

  final Paint _particlePaint = Paint()..style = PaintingStyle.fill;
  final Paint _streakPaint = Paint()..strokeCap = StrokeCap.round;
  final Paint _shockwavePaint = Paint()..style = PaintingStyle.stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = engine.frame;
    final center = Offset(size.width / 2, size.height / 2);
    final scale = math.min(size.width, size.height) * 0.5;
    final count = engine.activeParticleCount;

    // Dual expanding beat shockwave rings
    if (frame.beatImpulse > 0.03) {
      final shockR = scale * (0.16 + (1.0 - frame.beatImpulse) * 0.76);
      _shockwavePaint
        ..color = palette.primary.withValues(alpha: frame.beatImpulse * 0.85)
        ..strokeWidth = 2.2 + frame.beatImpulse * 4.5;
      canvas.drawCircle(center, shockR, _shockwavePaint);

      final innerShockR = shockR * 0.62;
      _shockwavePaint
        ..color = palette.tertiary.withValues(alpha: frame.beatImpulse * 0.55)
        ..strokeWidth = 1.5 + frame.beatImpulse * 2.5;
      canvas.drawCircle(center, innerShockR, _shockwavePaint);
    }

    // Center bass-breathing energy core
    _particlePaint.color = palette.secondary.withValues(
      alpha: 0.18 + frame.bass * 0.25 + frame.beatImpulse * 0.25,
    );
    canvas.drawCircle(center, 26 + frame.bass * 36 + frame.beatImpulse * 22, _particlePaint);

    _particlePaint.color = palette.primary.withValues(
      alpha: 0.45 + frame.bass * 0.45,
    );
    canvas.drawCircle(center, 12 + frame.bass * 18 + frame.beatImpulse * 12, _particlePaint);

    for (var i = 0; i < count; i++) {
      final p = engine.particles.particles[i];
      if (p.life <= 0) continue;
      final lifeRatio = (p.life / p.maxLife).clamp(0.0, 1.0);
      final px = center.dx + p.x * scale;
      final py = center.dy + p.y * scale;
      final tailX = px - p.vx * scale * 0.045;
      final tailY = py - p.vy * scale * 0.045;
      final color = Color.lerp(palette.primary, palette.tertiary, p.hueMix)!;

      _streakPaint
        ..color = color.withValues(alpha: lifeRatio * 0.90)
        ..strokeWidth = (p.size * (0.55 + lifeRatio * 0.85)).clamp(1.2, 6.0);
      canvas.drawLine(Offset(tailX, tailY), Offset(px, py), _streakPaint);
    }
  }

  @override
  bool shouldRepaint(covariant BeatExplosionPainter oldDelegate) =>
      oldDelegate.palette != palette || oldDelegate.engine != engine;
}

