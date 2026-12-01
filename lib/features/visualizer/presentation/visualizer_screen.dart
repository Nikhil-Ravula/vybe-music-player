import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/theme/theme_controller.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/features/player/application/playback_controller.dart';
import 'package:vybe_music/features/visualizer/painters/canvas_visualizers.dart';
import 'package:vybe_music/features/visualizer/shaders/shader_visualizer_widget.dart';
import 'package:vybe_music/features/visualizer/visualizer_controller.dart';
import 'package:vybe_music/shared/models/song_model.dart';
import 'package:vybe_music/shared/widgets/glass_card.dart';
import 'package:vybe_music/shared/widgets/neon_icon_button.dart';
import 'package:vybe_music/shared/widgets/vybe_nav_shell.dart';

/// Dedicated Audio-Reactive Visualizer screen hosting all 10 GPU/Canvas modes,
/// full-screen immersive mode, real-time band telemetry, and customization.
class VisualizerScreen extends ConsumerStatefulWidget {
  const VisualizerScreen({super.key});

  @override
  ConsumerState<VisualizerScreen> createState() => _VisualizerScreenState();
}

class _VisualizerScreenState extends ConsumerState<VisualizerScreen> {
  final VisualizerEngine _engine = VisualizerEngine();
  bool _showHud = true;

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _engine.dispose();
    super.dispose();
  }

  VisualizerPalette _resolvePalette(
    VybeThemeTokens vybe,
    int paletteOverrideIndex,
  ) {
    if (paletteOverrideIndex > 0 &&
        paletteOverrideIndex <= VybeAccentPreset.values.length) {
      final preset = VybeAccentPreset.values[paletteOverrideIndex - 1];
      return VisualizerPalette(
        primary: preset.primary,
        secondary: preset.secondary,
        tertiary: preset.tertiary,
      );
    }
    return VisualizerPalette(
      primary: vybe.accentPrimary,
      secondary: vybe.accentSecondary,
      tertiary: vybe.accentTertiary,
    );
  }

  void _syncSystemUi(bool fullScreen, bool isVisible) {
    if (fullScreen && isVisible) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeTab = ref.watch(activeShellTabProvider);
    final isTabVisible = activeTab == 2;

    final themeConfig = ref.watch(themeControllerProvider);
    final settings = ref.watch(visualizerSettingsProvider);
    final settingsCtrl = ref.read(visualizerSettingsProvider.notifier);
    final isPlaying = ref.watch(
      playbackControllerProvider.select((s) => s.isPlaying),
    );
    final song = ref.watch(currentSongProvider);
    final pbCtrl = ref.read(playbackControllerProvider.notifier);
    final vybe = context.vybe;
    final palette = _resolvePalette(vybe, settings.paletteOverrideIndex);

    _engine.configure(
      visible: isTabVisible,
      isPlaying: isPlaying,
      batterySaving: themeConfig.batterySavingMode,
      intensity: themeConfig.animationIntensity,
      sensitivity: settings.sensitivity,
      style: settings.style,
    );
    _syncSystemUi(settings.fullScreen, isTabVisible);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (settings.fullScreen) {
          setState(() => _showHud = !_showHud);
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Main GPU / Canvas Visualizer Stage with smooth style transitions
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 360),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: KeyedSubtree(
              key: ValueKey(settings.style),
              child: _buildVisualizerStage(settings.style, palette, song),
            ),
          ),

          // HUD Controls (auto-toggleable in Full-Screen Mode)
          if (!settings.fullScreen || _showHud)
            SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppConstants.spaceMd,
                  AppConstants.spaceSm,
                  AppConstants.spaceMd,
                  settings.fullScreen ? AppConstants.spaceMd : 96,
                ),
                child: Column(
                  children: [
                    // Top bar: style title, telemetry pill, customization & full-screen toggle
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                settings.style.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              _LiveBandMeters(
                                engine: _engine,
                                palette: palette,
                                isPlaying: isPlaying,
                              ),
                            ],
                          ),
                        ),
                        NeonIconButton(
                          icon: Icons.tune_rounded,
                          tooltip: 'Visualizer customization',
                          size: 40,
                          iconSize: 20,
                          onPressed: () => _showCustomizationSheet(context),
                        ),
                        const SizedBox(width: 8),
                        NeonIconButton(
                          icon: settings.fullScreen
                              ? Icons.fullscreen_exit_rounded
                              : Icons.fullscreen_rounded,
                          active: settings.fullScreen,
                          tooltip: settings.fullScreen
                              ? 'Exit full-screen'
                              : 'Full-screen mode',
                          size: 40,
                          iconSize: 20,
                          onPressed: () {
                            final next = !settings.fullScreen;
                            settingsCtrl.setFullScreen(next);
                            setState(() => _showHud = true);
                          },
                        ),
                      ],
                    ),

                    const Spacer(),

                    if (!isPlaying && song == null)
                      GlassCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Text(
                          'Play any local track to drive real-time PCM/FFT reactive motion.',
                          style: Theme.of(context).textTheme.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ),

                    const SizedBox(height: 10),

                    // 10-Style Horizontal Selector Strip
                    SizedBox(
                      height: 44,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: VisualizerStyle.values.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final style = VisualizerStyle.values[index];
                          final selected = style == settings.style;
                          return ChoiceChip(
                            avatar: Icon(
                              style.icon,
                              size: 16,
                              color: selected
                                  ? vybe.accentPrimary
                                  : VybeColors.textSecondary,
                            ),
                            label: Text(style.label),
                            selected: selected,
                            onSelected: (_) => settingsCtrl.setStyle(style),
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 10),

                    // Compact Transport Dock inside Visualizer
                    GlassCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  song?.title ?? 'No Active Track',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                Text(
                                  song?.artist ?? 'Select a song from Library',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.skip_previous_rounded),
                            onPressed: pbCtrl.skipPrevious,
                          ),
                          NeonIconButton(
                            icon: isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            primary: true,
                            size: 42,
                            iconSize: 24,
                            onPressed: pbCtrl.togglePlayPause,
                          ),
                          IconButton(
                            icon: const Icon(Icons.skip_next_rounded),
                            onPressed: pbCtrl.skipNext,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVisualizerStage(
    VisualizerStyle style,
    VisualizerPalette palette,
    SongModel? song,
  ) {
    return switch (style) {
      VisualizerStyle.circularSpectrum3d => CustomPaint(
          painter: CircularSpectrum3DPainter(
            engine: _engine,
            palette: palette,
          ),
          child: const SizedBox.expand(),
        ),
      VisualizerStyle.circularBassRings => CustomPaint(
          painter: CircularBassRingsPainter(
            engine: _engine,
            palette: palette,
          ),
          child: const SizedBox.expand(),
        ),
      VisualizerStyle.particleUniverse => CustomPaint(
          painter: ParticleUniversePainter(
            engine: _engine,
            palette: palette,
          ),
          child: const SizedBox.expand(),
        ),
      VisualizerStyle.floatingParticles => CustomPaint(
          painter: FloatingParticlesPainter(
            engine: _engine,
            palette: palette,
          ),
          child: const SizedBox.expand(),
        ),
      VisualizerStyle.frequencyBars => CustomPaint(
          painter: FrequencyBarsPainter(
            engine: _engine,
            palette: palette,
          ),
          child: const SizedBox.expand(),
        ),
      VisualizerStyle.holographicArtwork => HolographicArtworkVisualizer(
          engine: _engine,
          palette: palette,
          song: song,
        ),
      VisualizerStyle.dynamicNeonWaves => ShaderVisualizerView(
          shaderAsset: 'assets/shaders/neon_waves.frag',
          engine: _engine,
          palette: palette,
        ),
      VisualizerStyle.tunnel3d => ShaderVisualizerView(
          shaderAsset: 'assets/shaders/tunnel_3d.frag',
          engine: _engine,
          palette: palette,
          useTunnelPhase: true,
        ),
      VisualizerStyle.beatParticleExplosions => CustomPaint(
          painter: BeatExplosionPainter(
            engine: _engine,
            palette: palette,
          ),
          child: const SizedBox.expand(),
        ),
    };
  }

  void _showCustomizationSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: VybeColors.midnightBase,
      showDragHandle: true,
      builder: (_) => const _VisualizerCustomizationSheet(),
    );
  }
}

class _LiveBandMeters extends StatelessWidget {
  const _LiveBandMeters({
    required this.engine,
    required this.palette,
    required this.isPlaying,
  });

  final VisualizerEngine engine;
  final VisualizerPalette palette;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: engine,
      builder: (context, _) {
        final f = engine.frame;
        return Row(
          children: [
            _MiniMeter(label: 'BASS', value: f.bass, color: palette.primary),
            const SizedBox(width: 8),
            _MiniMeter(label: 'MID', value: f.mid, color: palette.secondary),
            const SizedBox(width: 8),
            _MiniMeter(label: 'HIGH', value: f.treble, color: palette.tertiary),
            if (!isPlaying) ...[
              const SizedBox(width: 8),
              Text('IDLE', style: Theme.of(context).textTheme.labelSmall),
            ],
          ],
        );
      },
    );
  }
}

class _MiniMeter extends StatelessWidget {
  const _MiniMeter({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 9.5),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: 28,
          height: 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              backgroundColor: Colors.white.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
      ],
    );
  }
}

class _VisualizerCustomizationSheet extends ConsumerWidget {
  const _VisualizerCustomizationSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(visualizerSettingsProvider);
    final settingsCtrl = ref.read(visualizerSettingsProvider.notifier);
    final themeConfig = ref.watch(themeControllerProvider);
    final themeCtrl = ref.read(themeControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppConstants.spaceMd,
          0,
          AppConstants.spaceMd,
          AppConstants.spaceLg,
        ),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Visualizer Settings', style: textTheme.headlineSmall),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Beat Sensitivity', style: textTheme.titleMedium),
              Text(
                '${settings.sensitivity.toStringAsFixed(2)}x',
                style: textTheme.labelMedium?.copyWith(color: vybe.accentPrimary),
              ),
            ],
          ),
          Slider(
            value: settings.sensitivity,
            min: 0.5,
            max: 1.8,
            divisions: 13,
            onChanged: settingsCtrl.setSensitivity,
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Motion Intensity', style: textTheme.titleMedium),
              Text(
                '${(themeConfig.animationIntensity * 100).round()}%',
                style: textTheme.labelMedium?.copyWith(color: vybe.accentPrimary),
              ),
            ],
          ),
          Slider(
            value: themeConfig.animationIntensity,
            min: 0.2,
            max: 1.0,
            divisions: 8,
            onChanged: themeCtrl.setAnimationIntensity,
          ),
          const SizedBox(height: 6),
          Text('Color Palette', style: textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('App Theme'),
                selected: settings.paletteOverrideIndex == 0,
                onSelected: (_) => settingsCtrl.setPaletteOverrideIndex(0),
              ),
              ...List.generate(VybeAccentPreset.values.length, (i) {
                final preset = VybeAccentPreset.values[i];
                final idx = i + 1;
                return ChoiceChip(
                  label: Text(preset.label),
                  selected: settings.paletteOverrideIndex == idx,
                  onSelected: (_) => settingsCtrl.setPaletteOverrideIndex(idx),
                );
              }),
            ],
          ),
          const Divider(height: 20),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text('Low-Power Mode (30 FPS)', style: textTheme.titleMedium),
            subtitle: Text(
              'Caps FFT rate & reduces particle count to save battery',
              style: textTheme.bodySmall,
            ),
            value: themeConfig.batterySavingMode,
            onChanged: themeCtrl.setBatterySavingMode,
          ),
        ],
        ),
      ),
    );
  }
}
