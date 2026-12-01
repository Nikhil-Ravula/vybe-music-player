import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';

/// SharedPreferences provider overridden at app bootstrap.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProvider must be overridden in ProviderScope.',
  );
});

abstract final class _ThemePrefKeys {
  static const accentPreset = 'vybe_theme_accent_preset';
  static const pureOled = 'vybe_theme_pure_oled';
  static const dynamicArt = 'vybe_theme_dynamic_art';
  static const batterySaving = 'vybe_battery_saving_mode';
  static const animIntensity = 'vybe_animation_intensity';
}

/// Manages user-customizable theme, accent colors, and adaptive battery mode.
class ThemeController extends Notifier<VybeThemeConfig> {
  @override
  VybeThemeConfig build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final presetName = prefs.getString(_ThemePrefKeys.accentPreset);
    final preset = VybeAccentPreset.values.firstWhere(
      (p) => p.name == presetName,
      orElse: () => VybeAccentPreset.neonCyan,
    );

    return VybeThemeConfig(
      accentPreset: preset,
      pureOledBlack: prefs.getBool(_ThemePrefKeys.pureOled) ?? false,
      dynamicArtworkTheme: prefs.getBool(_ThemePrefKeys.dynamicArt) ?? true,
      batterySavingMode: prefs.getBool(_ThemePrefKeys.batterySaving) ?? false,
      animationIntensity:
          (prefs.getDouble(_ThemePrefKeys.animIntensity) ?? 0.85)
              .clamp(0.2, 1.0),
    );
  }

  Future<void> setAccentPreset(VybeAccentPreset preset) async {
    state = state.copyWith(accentPreset: preset);
    await ref
        .read(sharedPreferencesProvider)
        .setString(_ThemePrefKeys.accentPreset, preset.name);
  }

  Future<void> setPureOledBlack(bool enabled) async {
    state = state.copyWith(pureOledBlack: enabled);
    await ref
        .read(sharedPreferencesProvider)
        .setBool(_ThemePrefKeys.pureOled, enabled);
  }

  Future<void> setDynamicArtworkTheme(bool enabled) async {
    state = state.copyWith(dynamicArtworkTheme: enabled);
    await ref
        .read(sharedPreferencesProvider)
        .setBool(_ThemePrefKeys.dynamicArt, enabled);
  }

  Future<void> setBatterySavingMode(bool enabled) async {
    state = state.copyWith(batterySavingMode: enabled);
    await ref
        .read(sharedPreferencesProvider)
        .setBool(_ThemePrefKeys.batterySaving, enabled);
  }

  Future<void> setAnimationIntensity(double intensity) async {
    final clamped = intensity.clamp(0.2, 1.0);
    state = state.copyWith(animationIntensity: clamped);
    await ref
        .read(sharedPreferencesProvider)
        .setDouble(_ThemePrefKeys.animIntensity, clamped);
  }

  void setDynamicArtworkColors({Color? primary, Color? secondary}) {
    if (primary == null) {
      state = state.copyWith(clearDynamicOverrides: true);
    } else {
      state = state.copyWith(
        dynamicPrimaryOverride: primary,
        dynamicSecondaryOverride: secondary,
      );
    }
  }
}

final themeControllerProvider =
    NotifierProvider<ThemeController, VybeThemeConfig>(ThemeController.new);

