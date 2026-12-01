import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/services/usage_stats_service.dart';
import 'package:vybe_music/shared/widgets/glass_card.dart';
import 'package:vybe_music/shared/widgets/vybe_background.dart';

enum _UsageMetric {
  hours('Hours'),
  songs('Songs'),
  battery('Battery %');

  const _UsageMetric(this.label);
  final String label;
}

/// 7-day offline activity & battery telemetry dashboard.
class UsageInsightsScreen extends ConsumerStatefulWidget {
  const UsageInsightsScreen({super.key});

  @override
  ConsumerState<UsageInsightsScreen> createState() =>
      _UsageInsightsScreenState();
}

class _UsageInsightsScreenState extends ConsumerState<UsageInsightsScreen> {
  _UsageMetric _metric = _UsageMetric.hours;

  @override
  Widget build(BuildContext context) {
    final asyncUsage = ref.watch(sevenDayUsageProvider);
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;

    return VybeBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => context.pop(),
          ),
          title: Text('7-Day Activity & Battery', style: textTheme.headlineSmall),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'Refresh stats',
              onPressed: () => ref.invalidate(sevenDayUsageProvider),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: 'Reset 7-day stats',
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Reset 7-day activity stats?'),
                    content: const Text(
                      'This clears local 7-day listening hours, song counts, and battery telemetry.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Reset'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await ref.read(usageStatsServiceProvider).clearUsage();
                  ref.invalidate(sevenDayUsageProvider);
                }
              },
            ),
          ],
        ),
        body: asyncUsage.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Text('Unable to load stats: $e', style: textTheme.bodyMedium),
          ),
          data: (summary) {
            final days = summary.days;
            final batterySub = summary.totalBatteryMah > 0
                ? '~${summary.totalBatteryMah.round()} mAh'
                : 'On battery';

            return SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppConstants.spaceMd,
                  AppConstants.spaceMd,
                  AppConstants.spaceMd,
                  AppConstants.spaceLg,
                ),
                children: [
                Row(
                  children: [
                    Expanded(
                      child: _SummaryCard(
                        icon: Icons.schedule_rounded,
                        label: 'Listening (7d)',
                        value: SevenDayUsageSummary.formatHoursMinutes(
                          summary.totalListeningMs,
                        ),
                        sub:
                            'Vis: ${SevenDayUsageSummary.formatHoursMinutes(summary.totalVisualizerMs)}',
                        color: vybe.accentPrimary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SummaryCard(
                        icon: Icons.music_note_rounded,
                        label: 'Songs Played',
                        value: '${summary.totalSongsPlayed}',
                        sub: 'Last 7 days',
                        color: vybe.accentSecondary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SummaryCard(
                        icon: Icons.battery_charging_full_rounded,
                        label: 'Battery Used',
                        value: '${summary.totalBatteryPct.toStringAsFixed(0)}%',
                        sub: batterySub,
                        color: vybe.accentTertiary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppConstants.spaceMd),
                GlassCard(
                  glow: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Daily Breakdown', style: textTheme.titleLarge),
                          SegmentedButton<_UsageMetric>(
                            showSelectedIcon: false,
                            segments: _UsageMetric.values
                                .map(
                                  (m) => ButtonSegment(
                                    value: m,
                                    label: Text(
                                      m.label,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                )
                                .toList(),
                            selected: {_metric},
                            onSelectionChanged: (set) {
                              setState(() => _metric = set.first);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        height: 170,
                        child: _SevenDayBarChart(
                          days: days,
                          metric: _metric,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppConstants.spaceMd),
                Text('DAY-BY-DAY LOG', style: textTheme.labelMedium),
                const SizedBox(height: 8),
                ...days.reversed.map((day) {
                  final battText = day.batteryMah > 0
                      ? '${day.batteryPct.toStringAsFixed(0)}% (~${day.batteryMah.round()} mAh)'
                      : '${day.batteryPct.toStringAsFixed(0)}%';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GlassCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 72,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(day.label, style: textTheme.titleMedium),
                                Text(day.date, style: textTheme.labelSmall),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                _MiniCol(
                                  label: 'Time',
                                  val: SevenDayUsageSummary.formatHoursMinutes(
                                    day.listeningMs,
                                  ),
                                  color: vybe.accentPrimary,
                                ),
                                _MiniCol(
                                  label: 'Songs',
                                  val: '${day.songsPlayed}',
                                  color: vybe.accentSecondary,
                                ),
                                _MiniCol(
                                  label: 'Battery',
                                  val: battText,
                                  color: vybe.accentTertiary,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 8),
                GlassCard(
                  child: Text(
                    'Accuracy note: Listening time and songs played are measured directly inside '
                    'Media3 MusicService (including screen-off playback). Battery consumption records '
                    'Android BatteryManager capacity & charge-counter drops observed while VYBE is '
                    'actively playing or running the visualizer on battery (charging periods excluded).',
                    style: textTheme.bodySmall?.copyWith(
                      color: VybeColors.textSecondary,
                    ),
                  ),
                ),
              ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleLarge?.copyWith(color: color),
          ),
          const SizedBox(height: 2),
          Text(label, style: textTheme.labelSmall),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

class _SevenDayBarChart extends StatelessWidget {
  const _SevenDayBarChart({
    required this.days,
    required this.metric,
  });

  final List<DailyUsagePoint> days;
  final _UsageMetric metric;

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) {
      return Center(
        child: Text(
          'No activity recorded yet.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }

    final values = days.map((d) {
      return switch (metric) {
        _UsageMetric.hours => d.listeningMs / 60_000.0, // minutes for scale
        _UsageMetric.songs => d.songsPlayed.toDouble(),
        _UsageMetric.battery => d.batteryPct,
      };
    }).toList();

    final maxVal = values.fold<double>(1.0, (m, v) => math.max(m, v));
    final vybe = context.vybe;
    final barColor = switch (metric) {
      _UsageMetric.hours => vybe.accentPrimary,
      _UsageMetric.songs => vybe.accentSecondary,
      _UsageMetric.battery => vybe.accentTertiary,
    };

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(days.length, (i) {
        final day = days[i];
        final raw = values[i];
        final ratio = (raw / maxVal).clamp(0.0, 1.0);
        final topLabel = switch (metric) {
          _UsageMetric.hours =>
            SevenDayUsageSummary.formatHoursMinutes(day.listeningMs),
          _UsageMetric.songs => '${day.songsPlayed}',
          _UsageMetric.battery => '${day.batteryPct.toStringAsFixed(0)}%',
        };

        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  topLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: raw > 0 ? barColor : VybeColors.textMuted,
                      ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      heightFactor: math.max(0.05, ratio),
                      widthFactor: 0.62,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              barColor.withValues(alpha: 0.35),
                              barColor,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  day.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

class _MiniCol extends StatelessWidget {
  const _MiniCol({
    required this.label,
    required this.val,
    required this.color,
  });

  final String label;
  final String val;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          val,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color),
        ),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

