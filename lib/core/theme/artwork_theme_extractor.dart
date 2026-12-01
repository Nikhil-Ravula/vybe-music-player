import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Extracts vibrant neon-compatible primary and secondary accent colors
/// completely offline from local album artwork bytes.
Future<({Color primary, Color secondary})?> extractArtworkAccentColors(
  Uint8List bytes,
) async {
  if (bytes.isEmpty) return null;
  try {
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 28,
      targetHeight: 28,
    );
    final frame = await codec.getNextFrame();
    final byteData =
        await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    frame.image.dispose();
    codec.dispose();
    if (byteData == null) return null;

    final data = byteData.buffer.asUint8List();
    final hueBuckets = List<double>.filled(24, 0.0);
    final satSums = List<double>.filled(24, 0.0);
    final countBuckets = List<int>.filled(24, 0);

    for (var i = 0; i + 3 < data.length; i += 4) {
      final r = data[i] / 255.0;
      final g = data[i + 1] / 255.0;
      final b = data[i + 2] / 255.0;
      final a = data[i + 3];
      if (a < 128) continue;

      final hsv = HSVColor.fromColor(Color.from(alpha: 1, red: r, green: g, blue: b));
      // Filter muddy darks, washed-out whites, and grays
      if (hsv.value < 0.22 || hsv.saturation < 0.24) continue;

      final bucket = ((hsv.hue / 360.0) * 24).floor().clamp(0, 23);
      final weight = hsv.saturation * (0.5 + hsv.value * 0.5);
      hueBuckets[bucket] += weight;
      satSums[bucket] += hsv.saturation;
      countBuckets[bucket]++;
    }

    var bestBucket = -1;
    var bestScore = 0.0;
    for (var b = 0; b < 24; b++) {
      if (hueBuckets[b] > bestScore) {
        bestScore = hueBuckets[b];
        bestBucket = b;
      }
    }
    if (bestBucket < 0 || countBuckets[bestBucket] == 0) return null;

    var secondBucket = -1;
    var secondScore = 0.0;
    for (var b = 0; b < 24; b++) {
      final dist = ((b - bestBucket).abs()).clamp(0, 24);
      final circularDist = dist > 12 ? 24 - dist : dist;
      if (circularDist >= 3 && hueBuckets[b] > secondScore) {
        secondScore = hueBuckets[b];
        secondBucket = b;
      }
    }

    final primaryHue = (bestBucket + 0.5) * 15.0;
    final primarySat =
        (satSums[bestBucket] / countBuckets[bestBucket]).clamp(0.65, 0.95);
    final primary = HSVColor.fromAHSV(1.0, primaryHue, primarySat, 0.96).toColor();

    final secondaryHue = secondBucket >= 0
        ? (secondBucket + 0.5) * 15.0
        : (primaryHue + 42.0) % 360.0;
    final secondary = HSVColor.fromAHSV(1.0, secondaryHue, 0.80, 0.92).toColor();

    return (primary: primary, secondary: secondary);
  } catch (_) {
    return null;
  }
}

