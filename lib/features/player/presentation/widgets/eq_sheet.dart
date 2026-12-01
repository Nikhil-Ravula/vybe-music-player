import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/features/player/application/playback_controller.dart';
import 'package:vybe_music/shared/widgets/glass_card.dart';

/// Hardware-backed Equalizer, Bass Boost, and Volume Normalization sheet.
class EqualizerSheet extends ConsumerWidget {
  const EqualizerSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pb = ref.watch(playbackControllerProvider);
    final eq = pb.eqState;
    final controller = ref.read(playbackControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppConstants.spaceMd,
          0,
          AppConstants.spaceMd,
          AppConstants.spaceLg,
        ),
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Audio DSP & Equalizer', style: textTheme.headlineSmall),
                Switch.adaptive(
                  value: eq.eqEnabled,
                  onChanged: eq.eqSupported ? controller.setEqEnabled : null,
                ),
              ],
            ),
            Text(
              eq.eqSupported
                  ? 'Real-time hardware DSP bound to Media3 audio session'
                  : 'Play a track first or check device hardware EQ support',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: AppConstants.spaceMd),
            Text('Sound Presets', style: textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: eq.presets.map((preset) {
                final selected = eq.activePreset == preset;
                return ChoiceChip(
                  label: Text(preset),
                  selected: selected,
                  onSelected: eq.eqSupported
                      ? (_) => controller.applyEqPreset(preset)
                      : null,
                );
              }).toList(),
            ),
            if (eq.bands.isNotEmpty) ...[
              const SizedBox(height: AppConstants.spaceMd),
              GlassCard(
                child: Column(
                  children: eq.bands.map((band) {
                    final db = (band.levelMb / 100.0).toStringAsFixed(1);
                    return Row(
                      children: [
                        SizedBox(
                          width: 58,
                          child: Text(
                            band.formattedFreq,
                            style: textTheme.labelMedium,
                          ),
                        ),
                        Expanded(
                          child: Slider(
                            value: band.levelMb
                                .toDouble()
                                .clamp(eq.minMb.toDouble(), eq.maxMb.toDouble()),
                            min: eq.minMb.toDouble(),
                            max: eq.maxMb.toDouble(),
                            onChanged: eq.eqSupported
                                ? (val) => controller.setEqBandLevel(
                                      band.index,
                                      val.round(),
                                    )
                                : null,
                          ),
                        ),
                        SizedBox(
                          width: 52,
                          child: Text(
                            '${db}dB',
                            textAlign: TextAlign.end,
                            style: textTheme.labelSmall?.copyWith(
                              color: vybe.accentPrimary,
                            ),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ],
            const SizedBox(height: AppConstants.spaceMd),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Bass Boost', style: textTheme.titleMedium),
                      Text(
                        '${(eq.bassBoostStrength / 10).round()}%',
                        style: textTheme.labelMedium?.copyWith(
                          color: vybe.accentPrimary,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: eq.bassBoostStrength.toDouble().clamp(0, 1000),
                    min: 0,
                    max: 1000,
                    divisions: 20,
                    onChanged: eq.bassBoostSupported
                        ? (v) => controller.setBassBoost(v.round())
                        : null,
                  ),
                  const Divider(height: 16),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Loudness Normalization',
                      style: textTheme.titleMedium,
                    ),
                    subtitle: Text(
                      eq.normalizationSupported
                          ? 'Applies subtle LoudnessEnhancer gain balancing'
                          : 'Unavailable until playback starts or unsupported by device',
                      style: textTheme.bodySmall,
                    ),
                    value: eq.normalizationEnabled,
                    onChanged: eq.normalizationSupported
                        ? controller.setNormalization
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppConstants.spaceSm),
            Text(
              'Audio stream: ${(pb.sampleRate / 1000).toStringAsFixed(1)} kHz • ${pb.channelCount}ch',
              style: textTheme.bodySmall?.copyWith(color: VybeColors.textMuted),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

