import 'package:material_ui/material_ui.dart';

/// Built-in futuristic accent palettes for VYBE.
enum VybeAccentPreset {
  neonCyan(
    label: 'Neon Cyan',
    primary: Color(0xFF00F0FF),
    secondary: Color(0xFF2979FF),
    tertiary: Color(0xFF8A2BFF),
  ),
  cyberViolet(
    label: 'Cyber Violet',
    primary: Color(0xFFB84DFF),
    secondary: Color(0xFF5B6CFF),
    tertiary: Color(0xFF00E5FF),
  ),
  solarPulse(
    label: 'Solar Pulse',
    primary: Color(0xFFFF2A85),
    secondary: Color(0xFFFFB800),
    tertiary: Color(0xFF7B2CBF),
  ),
  emeraldMatrix(
    label: 'Emerald Matrix',
    primary: Color(0xFF00FFA3),
    secondary: Color(0xFF00D2FF),
    tertiary: Color(0xFF38BDF8),
  );

  const VybeAccentPreset({
    required this.label,
    required this.primary,
    required this.secondary,
    required this.tertiary,
  });

  final String label;
  final Color primary;
  final Color secondary;
  final Color tertiary;
}

/// Core surface and text colors used across VYBE's futuristic dark UI.
abstract final class VybeColors {
  static const Color pureBlack = Color(0xFF000000);
  static const Color voidBlack = Color(0xFF05070D);
  static const Color midnightBase = Color(0xFF090D1A);
  static const Color deepSlate = Color(0xFF10172B);
  static const Color elevatedGlass = Color(0xFF162038);

  static const Color textPrimary = Color(0xFFF4F7FF);
  static const Color textSecondary = Color(0xFFA7B3CE);
  static const Color textMuted = Color(0xFF6A7694);

  static const Color success = Color(0xFF00E699);
  static const Color warning = Color(0xFFFFB84D);
  static const Color danger = Color(0xFFFF4D6D);
}

