import 'package:flutter_test/flutter_test.dart';
import 'package:vybe_music/services/usage_stats_service.dart';

void main() {
  group('SevenDayUsageSummary', () {
    test('aggregates 7-day listening time, songs played, and battery deltas',
        () {
      const summary = SevenDayUsageSummary(
        days: [
          DailyUsagePoint(
            date: '2026-11-30',
            label: 'Mon',
            listeningMs: 3_600_000,
            songsPlayed: 14,
            visualizerMs: 900_000,
            batteryPct: 3.0,
            batteryMah: 140.0,
          ),
          DailyUsagePoint(
            date: '2026-12-01',
            label: 'Today',
            listeningMs: 1_800_000,
            songsPlayed: 7,
            visualizerMs: 300_000,
            batteryPct: 2.0,
            batteryMah: 90.0,
          ),
        ],
      );

      expect(summary.totalListeningMs, 5_400_000);
      expect(summary.totalSongsPlayed, 21);
      expect(summary.totalVisualizerMs, 1_200_000);
      expect(summary.totalBatteryPct, closeTo(5.0, 1e-6));
      expect(summary.totalBatteryMah, closeTo(230.0, 1e-6));
      expect(
        SevenDayUsageSummary.formatHoursMinutes(summary.totalListeningMs),
        '1h 30m',
      );
      expect(SevenDayUsageSummary.formatHoursMinutes(0), '0m');
    });
  });
}

