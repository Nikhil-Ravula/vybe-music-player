import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/routes/app_routes.dart';
import 'package:vybe_music/core/theme/theme_controller.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/features/library/application/intelligence_providers.dart';
import 'package:vybe_music/features/library/application/library_controller.dart';
import 'package:vybe_music/features/player/application/playback_controller.dart';
import 'package:vybe_music/features/player/presentation/widgets/eq_sheet.dart';
import 'package:vybe_music/features/visualizer/visualizer_controller.dart';
import 'package:vybe_music/services/backup_service.dart';
import 'package:vybe_music/shared/widgets/glass_card.dart';

/// Settings screen providing live theme, accent, animation, battery, and privacy controls.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(themeControllerProvider);
    final controller = ref.read(themeControllerProvider.notifier);
    final pb = ref.watch(playbackControllerProvider);
    final pbController = ref.read(playbackControllerProvider.notifier);
    final visSettings = ref.watch(visualizerSettingsProvider);
    final visController = ref.read(visualizerSettingsProvider.notifier);
    final intelEnabled = ref.watch(intelligentFeaturesEnabledProvider);
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text('Settings', style: textTheme.headlineSmall),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppConstants.spaceMd,
          AppConstants.spaceSm,
          AppConstants.spaceMd,
          160,
        ),
        children: [
          Text('APPEARANCE & THEME', style: textTheme.labelMedium),
          const SizedBox(height: AppConstants.spaceSm),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Accent Color Preset', style: textTheme.titleMedium),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: VybeAccentPreset.values.map((preset) {
                    final selected = preset == config.accentPreset;
                    return InkWell(
                      borderRadius:
                          BorderRadius.circular(AppConstants.radiusPill),
                      onTap: () => controller.setAccentPreset(preset),
                      child: AnimatedContainer(
                        duration: AppConstants.animFast,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          borderRadius:
                              BorderRadius.circular(AppConstants.radiusPill),
                          color: selected
                              ? preset.primary.withValues(alpha: 0.18)
                              : Colors.white.withValues(alpha: 0.05),
                          border: Border.all(
                            color: selected
                                ? preset.primary
                                : Colors.white.withValues(alpha: 0.12),
                            width: selected ? 1.4 : 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: [preset.primary, preset.secondary],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              preset.label,
                              style: textTheme.labelLarge?.copyWith(
                                color: selected
                                    ? preset.primary
                                    : VybeColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const Divider(height: 28),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Pure OLED Black Mode', style: textTheme.titleMedium),
                  subtitle: Text(
                    'Use true #000000 void background to minimize OLED power draw',
                    style: textTheme.bodySmall,
                  ),
                  value: config.pureOledBlack,
                  onChanged: controller.setPureOledBlack,
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Dynamic Artwork Theme', style: textTheme.titleMedium),
                  subtitle: Text(
                    'Adapt accent glow to current album art (offline quantization)',
                    style: textTheme.bodySmall,
                  ),
                  value: config.dynamicArtworkTheme,
                  onChanged: controller.setDynamicArtworkTheme,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppConstants.spaceLg),
          Text('VISUALIZER & BATTERY', style: textTheme.labelMedium),
          const SizedBox(height: AppConstants.spaceSm),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Battery-Saving Mode', style: textTheme.titleMedium),
                  subtitle: Text(
                    'Disables glass blur, caps visualizer FPS & particle count',
                    style: textTheme.bodySmall,
                  ),
                  value: config.batterySavingMode,
                  onChanged: controller.setBatterySavingMode,
                ),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Animation Intensity', style: textTheme.titleMedium),
                    Text(
                      '${(config.animationIntensity * 100).round()}%',
                      style: textTheme.labelMedium?.copyWith(
                        color: vybe.accentPrimary,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: config.animationIntensity,
                  min: 0.2,
                  max: 1.0,
                  divisions: 8,
                  onChanged: controller.setAnimationIntensity,
                ),
                const Divider(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Visualizer Mode', style: textTheme.titleMedium),
                    DropdownButton<VisualizerStyle>(
                      value: visSettings.style,
                      dropdownColor: VybeColors.midnightBase,
                      underline: const SizedBox.shrink(),
                      items: VisualizerStyle.values
                          .map(
                            (style) => DropdownMenuItem(
                              value: style,
                              child: Text(style.label),
                            ),
                          )
                          .toList(),
                      onChanged: (s) {
                        if (s != null) visController.setStyle(s);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppConstants.spaceLg),
          Text('PLAYBACK & AUDIO QUALITY', style: textTheme.labelMedium),
          const SizedBox(height: AppConstants.spaceSm),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Crossfade Duration', style: textTheme.titleMedium),
                    Text(
                      pb.crossfadeSeconds == 0
                          ? 'Gapless'
                          : '${pb.crossfadeSeconds}s',
                      style: textTheme.labelMedium?.copyWith(
                        color: vybe.accentPrimary,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: pb.crossfadeSeconds.toDouble(),
                  min: 0,
                  max: 8,
                  divisions: 8,
                  onChanged: (v) => pbController.setCrossfadeSeconds(v.round()),
                ),
                const Divider(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.equalizer_rounded,
                    color: vybe.accentPrimary,
                  ),
                  title: Text('Equalizer & Bass Boost', style: textTheme.titleMedium),
                  subtitle: Text(
                    'Active stream: ${(pb.sampleRate / 1000).toStringAsFixed(1)} kHz • ${pb.channelCount}ch • ${pb.eqState.activePreset}',
                    style: textTheme.bodySmall,
                  ),
                  onTap: () => showModalBottomSheet<void>(
                    context: context,
                    backgroundColor: VybeColors.midnightBase,
                    isScrollControlled: true,
                    showDragHandle: true,
                    builder: (_) => const EqualizerSheet(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppConstants.spaceLg),
          Text('LIBRARY & DATA', style: textTheme.labelMedium),
          const SizedBox(height: AppConstants.spaceSm),
          GlassCard(
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.sync_rounded, color: vybe.accentPrimary),
                  title: Text('Rescan Local Music', style: textTheme.titleMedium),
                  subtitle: Text(
                    'Re-index Android MediaStore audio files & artwork',
                    style: textTheme.bodySmall,
                  ),
                  onTap: () async {
                    await ref
                        .read(libraryControllerProvider.notifier)
                        .rescanLibrary();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Local music library rescanned.'),
                        ),
                      );
                    }
                  },
                ),
                const Divider(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.delete_sweep_rounded,
                    color: VybeColors.warning,
                  ),
                  title: Text(
                    'Clear Listening History',
                    style: textTheme.titleMedium,
                  ),
                  subtitle: Text(
                    'Reset recently played and play counts stored locally',
                    style: textTheme.bodySmall,
                  ),
                  onTap: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Clear listening history?'),
                        content: const Text(
                          'This resets local play counts and recently played history.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Clear'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) {
                      await ref
                          .read(libraryControllerProvider.notifier)
                          .clearHistory();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Listening history cleared.'),
                          ),
                        );
                      }
                    }
                  },
                ),
                const Divider(height: 16),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Offline Smart Playlists & Insights',
                    style: textTheme.titleMedium,
                  ),
                  subtitle: Text(
                    'Local mood estimation, recommendations & listening stats',
                    style: textTheme.bodySmall,
                  ),
                  value: intelEnabled,
                  onChanged: ref
                      .read(intelligentFeaturesEnabledProvider.notifier)
                      .setEnabled,
                ),
                const Divider(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.bar_chart_rounded, color: vybe.accentPrimary),
                  title: Text(
                    '7-Day Usage & Battery Stats',
                    style: textTheme.titleMedium,
                  ),
                  subtitle: Text(
                    'Hours listened, songs played & battery consumption',
                    style: textTheme.bodySmall,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(AppRoutes.insights),
                ),
                const Divider(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.upload_rounded, color: vybe.accentPrimary),
                  title: Text('Export Local Backup', style: textTheme.titleMedium),
                  subtitle: Text(
                    'Save playlists, favourites, lyrics & settings as JSON',
                    style: textTheme.bodySmall,
                  ),
                  onTap: () async {
                    try {
                      final ok =
                          await ref.read(backupServiceProvider).exportBackup();
                      if (ok && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Local backup exported successfully.'),
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Export failed: $e')),
                        );
                      }
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.download_rounded, color: vybe.accentSecondary),
                  title: Text('Restore Local Backup', style: textTheme.titleMedium),
                  subtitle: Text(
                    'Import playlists, favourites, stats & settings from JSON',
                    style: textTheme.bodySmall,
                  ),
                  onTap: () async {
                    try {
                      final res =
                          await ref.read(backupServiceProvider).importBackup();
                      if (res != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Restored ${res.playlistsRestored} playlists & ${res.favouritesRestored} favourites.',
                            ),
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Restore failed: $e')),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppConstants.spaceLg),
          Text('PRIVACY & ABOUT', style: textTheme.labelMedium),
          const SizedBox(height: AppConstants.spaceSm),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        'assets/images/vybe_logo.png',
                        width: 28,
                        height: 28,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${AppConstants.appName} v${AppConstants.appVersion}',
                      style: textTheme.titleMedium,
                    ),
                    const Spacer(),
                    Icon(
                      Icons.verified_user_rounded,
                      color: VybeColors.success,
                      size: 18,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(AppConstants.privacySummary, style: textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

