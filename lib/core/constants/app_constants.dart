/// Core constants for the VYBE offline music player.
abstract final class AppConstants {
  static const String appName = 'VYBE';
  static const String appTagline = 'Audio-Reactive Offline Music Engine';
  static const String appVersion = '1.0.0';

  // Design spacing scale
  static const double spaceXs = 4.0;
  static const double spaceSm = 8.0;
  static const double spaceMd = 16.0;
  static const double spaceLg = 24.0;
  static const double spaceXl = 32.0;

  // Radii
  static const double radiusSm = 12.0;
  static const double radiusMd = 18.0;
  static const double radiusLg = 24.0;
  static const double radiusPill = 999.0;

  // Animation durations
  static const Duration animFast = Duration(milliseconds: 180);
  static const Duration animMedium = Duration(milliseconds: 320);
  static const Duration animSlow = Duration(milliseconds: 520);

  // Privacy statement
  static const String privacySummary =
      'VYBE operates 100% offline. No internet permission, no analytics, '
      'no accounts, and no cloud uploads. Audio analysis runs strictly on '
      'decoded local playback samples—never your microphone.';
}

