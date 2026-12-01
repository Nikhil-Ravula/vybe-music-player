import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_typography.dart';

/// User-customizable theme and performance configuration for VYBE.
@immutable
class VybeThemeConfig {
  const VybeThemeConfig({
    this.accentPreset = VybeAccentPreset.neonCyan,
    this.pureOledBlack = false,
    this.dynamicArtworkTheme = true,
    this.batterySavingMode = false,
    this.animationIntensity = 0.85,
    this.dynamicPrimaryOverride,
    this.dynamicSecondaryOverride,
  });

  final VybeAccentPreset accentPreset;
  final bool pureOledBlack;
  final bool dynamicArtworkTheme;
  final bool batterySavingMode;
  final double animationIntensity;
  final Color? dynamicPrimaryOverride;
  final Color? dynamicSecondaryOverride;

  Color get effectivePrimary =>
      (dynamicArtworkTheme ? dynamicPrimaryOverride : null) ??
      accentPreset.primary;

  Color get effectiveSecondary =>
      (dynamicArtworkTheme ? dynamicSecondaryOverride : null) ??
      accentPreset.secondary;

  Color get effectiveTertiary => accentPreset.tertiary;

  double get effectiveIntensity =>
      batterySavingMode ? (animationIntensity * 0.5).clamp(0.2, 0.55) : animationIntensity;

  VybeThemeConfig copyWith({
    VybeAccentPreset? accentPreset,
    bool? pureOledBlack,
    bool? dynamicArtworkTheme,
    bool? batterySavingMode,
    double? animationIntensity,
    Color? dynamicPrimaryOverride,
    Color? dynamicSecondaryOverride,
    bool clearDynamicOverrides = false,
  }) {
    return VybeThemeConfig(
      accentPreset: accentPreset ?? this.accentPreset,
      pureOledBlack: pureOledBlack ?? this.pureOledBlack,
      dynamicArtworkTheme: dynamicArtworkTheme ?? this.dynamicArtworkTheme,
      batterySavingMode: batterySavingMode ?? this.batterySavingMode,
      animationIntensity: animationIntensity ?? this.animationIntensity,
      dynamicPrimaryOverride: clearDynamicOverrides
          ? null
          : (dynamicPrimaryOverride ?? this.dynamicPrimaryOverride),
      dynamicSecondaryOverride: clearDynamicOverrides
          ? null
          : (dynamicSecondaryOverride ?? this.dynamicSecondaryOverride),
    );
  }
}

/// Custom ThemeExtension exposing VYBE's glassmorphic & neon design tokens.
@immutable
class VybeThemeTokens extends ThemeExtension<VybeThemeTokens> {
  const VybeThemeTokens({
    required this.backgroundBase,
    required this.backgroundElevated,
    required this.glassFill,
    required this.glassBorder,
    required this.accentPrimary,
    required this.accentSecondary,
    required this.accentTertiary,
    required this.enableBlur,
    required this.animationScale,
  });

  final Color backgroundBase;
  final Color backgroundElevated;
  final Color glassFill;
  final Color glassBorder;
  final Color accentPrimary;
  final Color accentSecondary;
  final Color accentTertiary;
  final bool enableBlur;
  final double animationScale;

  LinearGradient get accentGradient => LinearGradient(
        colors: [accentPrimary, accentSecondary, accentTertiary],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  @override
  VybeThemeTokens copyWith({
    Color? backgroundBase,
    Color? backgroundElevated,
    Color? glassFill,
    Color? glassBorder,
    Color? accentPrimary,
    Color? accentSecondary,
    Color? accentTertiary,
    bool? enableBlur,
    double? animationScale,
  }) {
    return VybeThemeTokens(
      backgroundBase: backgroundBase ?? this.backgroundBase,
      backgroundElevated: backgroundElevated ?? this.backgroundElevated,
      glassFill: glassFill ?? this.glassFill,
      glassBorder: glassBorder ?? this.glassBorder,
      accentPrimary: accentPrimary ?? this.accentPrimary,
      accentSecondary: accentSecondary ?? this.accentSecondary,
      accentTertiary: accentTertiary ?? this.accentTertiary,
      enableBlur: enableBlur ?? this.enableBlur,
      animationScale: animationScale ?? this.animationScale,
    );
  }

  @override
  VybeThemeTokens lerp(ThemeExtension<VybeThemeTokens>? other, double t) {
    if (other is! VybeThemeTokens) return this;
    return VybeThemeTokens(
      backgroundBase: Color.lerp(backgroundBase, other.backgroundBase, t)!,
      backgroundElevated:
          Color.lerp(backgroundElevated, other.backgroundElevated, t)!,
      glassFill: Color.lerp(glassFill, other.glassFill, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
      accentPrimary: Color.lerp(accentPrimary, other.accentPrimary, t)!,
      accentSecondary: Color.lerp(accentSecondary, other.accentSecondary, t)!,
      accentTertiary: Color.lerp(accentTertiary, other.accentTertiary, t)!,
      enableBlur: t < 0.5 ? enableBlur : other.enableBlur,
      animationScale: lerpDouble(animationScale, other.animationScale, t) ??
          animationScale,
    );
  }
}

extension VybeThemeContext on BuildContext {
  VybeThemeTokens get vybe =>
      Theme.of(this).extension<VybeThemeTokens>()!;
}

/// Builds the complete Material 3 dark ThemeData with VYBE tokens.
ThemeData buildVybeTheme(VybeThemeConfig config) {
  final bgBase =
      config.pureOledBlack ? VybeColors.pureBlack : VybeColors.voidBlack;
  final bgElevated =
      config.pureOledBlack ? VybeColors.voidBlack : VybeColors.midnightBase;
  final primary = config.effectivePrimary;
  final secondary = config.effectiveSecondary;
  final tertiary = config.effectiveTertiary;

  final tokens = VybeThemeTokens(
    backgroundBase: bgBase,
    backgroundElevated: bgElevated,
    glassFill: (config.pureOledBlack
            ? VybeColors.midnightBase
            : VybeColors.elevatedGlass)
        .withValues(alpha: 0.56),
    glassBorder: primary.withValues(alpha: 0.22),
    accentPrimary: primary,
    accentSecondary: secondary,
    accentTertiary: tertiary,
    enableBlur: !config.batterySavingMode,
    animationScale: config.effectiveIntensity,
  );

  final colorScheme = ColorScheme.dark(
    primary: primary,
    secondary: secondary,
    tertiary: tertiary,
    surface: bgElevated,
    onPrimary: VybeColors.voidBlack,
    onSecondary: VybeColors.textPrimary,
    onSurface: VybeColors.textPrimary,
    error: VybeColors.danger,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: bgBase,
    textTheme: buildVybeTextTheme(),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: VybeColors.textPrimary,
    ),
    iconTheme: const IconThemeData(color: VybeColors.textPrimary, size: 22),
    dividerColor: Colors.white.withValues(alpha: 0.08),
    sliderTheme: SliderThemeData(
      activeTrackColor: primary,
      inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
      thumbColor: primary,
      overlayColor: primary.withValues(alpha: 0.16),
      trackHeight: 3.0,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return primary;
        return VybeColors.textSecondary;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return primary.withValues(alpha: 0.35);
        }
        return Colors.white.withValues(alpha: 0.12);
      }),
    ),
    extensions: [tokens],
  );
}

