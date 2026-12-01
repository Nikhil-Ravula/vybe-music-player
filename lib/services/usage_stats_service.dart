import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DailyUsagePoint {
  const DailyUsagePoint({
    required this.date,
    required this.label,
    required this.listeningMs,
    required this.songsPlayed,
    required this.visualizerMs,
    required this.batteryPct,
    required this.batteryMah,
  });

  final String date;
  final String label;
  final int listeningMs;
  final int songsPlayed;
  final int visualizerMs;
  final double batteryPct;
  final double batteryMah;

  double get listeningHours => listeningMs / 3_600_000.0;
}

class SevenDayUsageSummary {
  const SevenDayUsageSummary({required this.days});

  final List<DailyUsagePoint> days;

  int get totalListeningMs =>
      days.fold(0, (sum, d) => sum + d.listeningMs);

  int get totalSongsPlayed =>
      days.fold(0, (sum, d) => sum + d.songsPlayed);

  int get totalVisualizerMs =>
      days.fold(0, (sum, d) => sum + d.visualizerMs);

  double get totalBatteryPct =>
      days.fold(0.0, (sum, d) => sum + d.batteryPct);

  double get totalBatteryMah =>
      days.fold(0.0, (sum, d) => sum + d.batteryMah);

  static String formatHoursMinutes(int ms) {
    if (ms <= 0) return '0m';
    final totalMinutes = (ms / 60_000).floor();
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    if (hours > 0) {
      return '${hours}h ${mins}m';
    }
    if (totalMinutes == 0 && ms > 0) {
      return '<1m';
    }
    return '${mins}m';
  }
}

/// Reads 7-day local listening hours, song counts, and BatteryManager telemetry.
class UsageStatsService {
  static const _channel = MethodChannel('com.vybe.music/core');

  Future<SevenDayUsageSummary> fetchSevenDayUsage() async {
    try {
      final raw = await _channel
          .invokeListMethod<Map<Object?, Object?>>('getSevenDayUsage');
      if (raw == null) return const SevenDayUsageSummary(days: []);
      final points = raw.map((item) {
        return DailyUsagePoint(
          date: (item['date'] as String?) ?? '',
          label: (item['label'] as String?) ?? '',
          listeningMs: (item['listeningMs'] as num?)?.toInt() ?? 0,
          songsPlayed: (item['songsPlayed'] as num?)?.toInt() ?? 0,
          visualizerMs: (item['visualizerMs'] as num?)?.toInt() ?? 0,
          batteryPct: (item['batteryPct'] as num?)?.toDouble() ?? 0.0,
          batteryMah: (item['batteryMah'] as num?)?.toDouble() ?? 0.0,
        );
      }).toList();
      return SevenDayUsageSummary(days: points);
    } catch (_) {
      return const SevenDayUsageSummary(days: []);
    }
  }

  Future<void> clearUsage() async {
    try {
      await _channel.invokeMethod<void>('clearSevenDayUsage');
    } catch (_) {}
  }
}

final usageStatsServiceProvider = Provider<UsageStatsService>((ref) {
  return UsageStatsService();
});

final sevenDayUsageProvider = FutureProvider<SevenDayUsageSummary>((ref) {
  return ref.watch(usageStatsServiceProvider).fetchSevenDayUsage();
});

