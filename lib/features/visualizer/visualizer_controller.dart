import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/theme/theme_controller.dart';
import 'package:vybe_music/features/visualizer/audio_data.dart';
import 'package:vybe_music/features/visualizer/beat_detector.dart';
import 'package:vybe_music/features/visualizer/particle_pool.dart';

/// Selectable audio-reactive visualizer styles in VYBE.
enum VisualizerStyle {
  circularSpectrum3d('3D Circular Spectrum', Icons.donut_large_rounded),
  circularBassRings('Circular Bass Rings', Icons.radio_button_checked_rounded),
  particleUniverse('Particle Universe', Icons.auto_awesome_rounded),
  floatingParticles('Floating Particles', Icons.grain_rounded),
  frequencyBars('Frequency Spectrum Bars', Icons.equalizer_rounded),
  holographicArtwork('Holographic Album Art', Icons.album_rounded),
  dynamicNeonWaves('Dynamic Neon Waves', Icons.water_rounded),
  tunnel3d('3D Tunnel', Icons.motion_photos_on_rounded),
  beatParticleExplosions('Beat Explosions', Icons.flare_rounded);

  const VisualizerStyle(this.label, this.icon);
  final String label;
  final IconData icon;
}

abstract final class _VisPrefKeys {
  static const style = 'vybe_vis_style';
  static const sensitivity = 'vybe_vis_sensitivity';
  static const customColorIndex = 'vybe_vis_palette_index';
}

class VisualizerSettingsState {
  const VisualizerSettingsState({
    this.style = VisualizerStyle.circularSpectrum3d,
    this.sensitivity = 1.0,
    this.fullScreen = false,
    this.paletteOverrideIndex = 0, // 0 = Follow App Theme
  });

  final VisualizerStyle style;
  final double sensitivity;
  final bool fullScreen;
  final int paletteOverrideIndex;

  VisualizerSettingsState copyWith({
    VisualizerStyle? style,
    double? sensitivity,
    bool? fullScreen,
    int? paletteOverrideIndex,
  }) {
    return VisualizerSettingsState(
      style: style ?? this.style,
      sensitivity: sensitivity ?? this.sensitivity,
      fullScreen: fullScreen ?? this.fullScreen,
      paletteOverrideIndex: paletteOverrideIndex ?? this.paletteOverrideIndex,
    );
  }
}

class VisualizerSettingsController extends Notifier<VisualizerSettingsState> {
  @override
  VisualizerSettingsState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final styleName = prefs.getString(_VisPrefKeys.style);
    final style = VisualizerStyle.values.firstWhere(
      (s) => s.name == styleName,
      orElse: () => VisualizerStyle.circularSpectrum3d,
    );
    final sensitivity =
        (prefs.getDouble(_VisPrefKeys.sensitivity) ?? 1.0).clamp(0.5, 1.8);
    final paletteIdx = prefs.getInt(_VisPrefKeys.customColorIndex) ?? 0;

    return VisualizerSettingsState(
      style: style,
      sensitivity: sensitivity,
      paletteOverrideIndex: paletteIdx,
    );
  }

  Future<void> setStyle(VisualizerStyle style) async {
    state = state.copyWith(style: style);
    await ref
        .read(sharedPreferencesProvider)
        .setString(_VisPrefKeys.style, style.name);
  }

  Future<void> setSensitivity(double value) async {
    final clamped = value.clamp(0.5, 1.8);
    state = state.copyWith(sensitivity: clamped);
    await ref
        .read(sharedPreferencesProvider)
        .setDouble(_VisPrefKeys.sensitivity, clamped);
  }

  void setFullScreen(bool enabled) {
    state = state.copyWith(fullScreen: enabled);
  }

  Future<void> setPaletteOverrideIndex(int index) async {
    state = state.copyWith(paletteOverrideIndex: index);
    await ref
        .read(sharedPreferencesProvider)
        .setInt(_VisPrefKeys.customColorIndex, index);
  }
}

final visualizerSettingsProvider =
    NotifierProvider<VisualizerSettingsController, VisualizerSettingsState>(
  VisualizerSettingsController.new,
);

/// Coordinates native PCM/FFT stream lifecycle, particle simulation, and repaint
/// notifications strictly without triggering Flutter widget tree rebuilds.
class VisualizerEngine extends ChangeNotifier with WidgetsBindingObserver {
  VisualizerEngine() {
    WidgetsBinding.instance.addObserver(this);
  }

  static const _ctrlChannel = MethodChannel('com.vybe.music/visualizer_ctrl');
  static const _dataChannel = EventChannel('com.vybe.music/visualizer');

  final AudioFrameData frame = AudioFrameData();
  final SpectrumPeakTracker tracker = SpectrumPeakTracker();
  final ParticlePool particles = ParticlePool(capacity: 360);

  StreamSubscription<dynamic>? _streamSub;
  Ticker? _ticker;
  Duration _lastTick = Duration.zero;

  bool _routeVisible = false;
  bool _appResumed = true;
  bool _isPlaying = false;
  bool _batterySaving = false;
  double _intensity = 0.85;
  double _sensitivity = 1.0;
  VisualizerStyle _style = VisualizerStyle.circularSpectrum3d;

  bool get isRunning => _routeVisible && _appResumed;
  bool get batterySaving => _batterySaving;
  double get intensity => _intensity;
  int get activeParticleCount => _batterySaving ? 140 : 320;

  void configure({
    required bool visible,
    required bool isPlaying,
    required bool batterySaving,
    required double intensity,
    required double sensitivity,
    required VisualizerStyle style,
  }) {
    final changedLifecycle =
        _routeVisible != visible || _batterySaving != batterySaving || _sensitivity != sensitivity;
    _routeVisible = visible;
    _isPlaying = isPlaying;
    _batterySaving = batterySaving;
    _intensity = batterySaving ? (intensity * 0.6).clamp(0.25, 0.6) : intensity;
    _sensitivity = sensitivity;
    _style = style;

    if (changedLifecycle) {
      _syncPipeline();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed != resumed) {
      _appResumed = resumed;
      _syncPipeline();
    }
  }

  void _syncPipeline() {
    final shouldRun = _routeVisible && _appResumed;
    if (shouldRun) {
      _startNativeAndTicker();
    } else {
      _stopNativeAndTicker();
    }
  }

  void _startNativeAndTicker() {
    _streamSub ??= _dataChannel.receiveBroadcastStream().listen(
      (event) {
        if (event is Float64List) {
          frame.updateFromRaw(event, intensity: _intensity);
        }
      },
      onError: (_) {},
    );

    _sendNativeConfig(visible: true);

    _ticker ??= Ticker(_onTick);
    if (!_ticker!.isActive) {
      _lastTick = Duration.zero;
      _ticker!.start();
    }
  }

  void _stopNativeAndTicker() {
    _ticker?.stop();
    _lastTick = Duration.zero;
    _sendNativeConfig(visible: false);
    _streamSub?.cancel();
    _streamSub = null;
    frame.decayToZero();
    tracker.reset();
    notifyListeners();
  }

  Future<void> _sendNativeConfig({required bool visible}) async {
    try {
      await _ctrlChannel.invokeMethod<void>('setConfig', {
        'visible': visible,
        'fpsCap': _batterySaving ? 30 : 60,
        'sensitivity': _sensitivity,
      });
    } catch (_) {}
  }

  void _onTick(Duration elapsed) {
    final dt = _lastTick == Duration.zero
        ? (1.0 / 60.0)
        : ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.001, 0.05);
    _lastTick = elapsed;

    if (!_isPlaying) {
      frame.decayToZero();
    }

    tracker.update(frame, dt, isPlaying: _isPlaying);

    switch (_style) {
      case VisualizerStyle.particleUniverse:
        particles.stepUniverse(
          dt,
          frame,
          activeCount: activeParticleCount,
          intensity: _intensity,
        );
      case VisualizerStyle.floatingParticles:
        particles.stepFloating(
          dt,
          frame,
          activeCount: activeParticleCount,
          intensity: _intensity,
        );
      case VisualizerStyle.beatParticleExplosions:
        particles.stepExplosions(
          dt,
          frame,
          activeCount: activeParticleCount,
          intensity: _intensity,
        );
      default:
        break;
    }

    notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.dispose();
    _ticker = null;
    _streamSub?.cancel();
    _streamSub = null;
    _sendNativeConfig(visible: false);
    super.dispose();
  }
}

