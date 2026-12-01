# VYBE — Futuristic Audio-Reactive Offline Android Music Player

**VYBE** is a standalone, offline-first Android music player built with **Flutter (Dart)**, **native Kotlin (AndroidX Media3)**, **Drift (SQLite)**, and **GLSL fragment shaders**.

---

## Key Capabilities

1. **100% Offline Local Playback & MediaStore Indexing**
   - Automatically indexes device audio via Android `MediaStore` (`content://` URIs—zero file duplication) with debounced `ContentObserver` auto-rescan.
   - Supports MP3, FLAC, WAV, AAC/M4A, OGG, and OPUS via Media3 `ExoPlayer`.
   - Gapless playback, configurable equal-power crossfade (`0s–8s`), `0.5x–2.0x` playback speed, shuffle, repeat (`off`, `all`, `one`), queue reordering, countdown & end-of-track sleep timer, and session restoration across restarts.
2. **Genuine Real-Time PCM/FFT Audio-Reactive Visualizers**
   - Intercepts decoded PCM samples inside ExoPlayer's `DefaultAudioSink` via `TeeAudioProcessor` (`VybeAudioBufferSink.kt`)—never microphone input or fake animations.
   - Runs a zero-allocation-per-frame `2048`-sample Hann-windowed radix-2 FFT (`FftAnalyzer.kt`) computing **Bass (20–250 Hz)**, **Midrange (250–4000 Hz)**, **Treble (4–20 kHz)**, 64 logarithmic spectrum bins, and monotonic spectral-flux beat detection.
   - Includes **9 curated visualizer styles** powered by GLSL fragment shaders (`neon_waves.frag`, `tunnel_3d.frag`, `holographic_disc.frag`) and object-pooled `CustomPainter`s:
     1. 3D Circular Spectrum
     2. Circular Bass Rings
     3. Particle Universe
     4. Floating Particles
     5. Frequency Spectrum Bars
     6. Holographic Album Art
     7. Dynamic Neon Waves *(GLSL)*
     8. 3D Tunnel *(GLSL)*
     9. Beat Explosions
   - Stops native FFT analysis and GPU rendering immediately when hidden, backgrounded, or when the screen turns off (`ACTION_SCREEN_OFF`).
3. **Android Lock-Screen, Notification, Widget & Auto Integration**
   - `MusicService` (`MediaLibraryService`) manages `MediaSession`, Android 14 `MediaStyle` lock-screen/notification controls with high-res album art, Bluetooth/headphone button routing (`MediaButtonReceiver` + `setHandleAudioBecomingNoisy`), audio focus, a Home-Screen widget (`VybeWidgetProvider`), and an Android Auto browse tree.
4. **Hardware Audio DSP, Lyrics, Playlists & Offline Intelligence**
   - Real Android `Equalizer` (band sliders + 6 presets), `BassBoost`, and `LoudnessEnhancer` normalization bound to `audioSessionId`.
   - Local `.lrc` synchronized lyrics (`LrcParser` + SAF `.lrc` picker).
   - Drift SQLite local playlists (create, rename, delete, add/remove, drag-to-reorder), favourites, duplicate song detection, offline dynamic artwork theming, smart playlists, local mood/energy estimation, and SAF JSON backup & restore.
5. **7-Day Activity & Battery Insights (`UsageTracker.kt` + `UsageInsightsScreen`)**
   - Tracks 7-day local listening hours (including background & screen-off playback), songs played, visualizer active time, and observed Android `BatteryManager` capacity (`%`) and charge-counter (`mAh`) deltas while on battery (charging periods excluded), visualized in an interactive 7-day bar chart.
6. **Battery & Scroll Performance Engineering**
   - Bounded 350-entry in-memory LRU artwork cache with synchronous cache hits and `cacheWidth`/`cacheHeight` decoding, fixed `itemExtent` song lists, `RepaintBoundary` isolation, and zero per-item `BackdropFilter` blur overdraw.

---

## Architecture Overview

```text
lib/
  app.dart                      # Root MaterialApp.router + offline dynamic artwork theme sync
  core/
    constants/                  # Spacing, radii, privacy summary, app metadata
    routes/                     # GoRouter StatefulShellRoute + modal Now Playing & Insights
    theme/                      # Design tokens, accent presets, Skia artwork color extractor
    utils/                      # Duplicate detector, formatters, LRC parser
  data/
    database/                   # Drift SQLite tables, DAOs, migrations (vybe_library.sqlite)
  features/
    home/ library/ player/ visualizer/ playlists/ lyrics/ settings/ stats/
  services/                     # MediaStore, Media3 playback, lyrics, mood, backup, 7-day stats
  shared/                       # Reusable GlassCard, ArtworkImage, SongTile, MiniPlayer, NavShell
android/app/src/main/kotlin/com/vybe/music/vybe_music/
  audio/                        # MusicService, FftAnalyzer, VybeAudioBufferSink, AudioEffectController, MediaStoreScanner, UsageTracker
  bridge/                       # Method/EventChannel handlers, PermissionHelper, LyricsHelper, BackupHelper
  widget/                       # VybeWidgetProvider (Home-Screen widget)
assets/shaders/                 # neon_waves.frag, tunnel_3d.frag, holographic_disc.frag
```

---

## Technology & Dependency Stack

- **Flutter / Dart:** `flutter_riverpod` (`^3.5.0`), `go_router` (`^18.1.5`), `drift` (`^2.35.4`), `sqlite3_flutter_libs`, `path_provider`, `shared_preferences` (`^2.5.6`), `path`, `material_ui`
- **Dev Dependencies:** `drift_dev`, `build_runner`, `flutter_test`, `flutter_lints`
- **Android Native (Kotlin):** `androidx.media3:media3-exoplayer:1.5.1`, `media3-session:1.5.1`, `media3-common:1.5.1`, `media3-ui:1.5.1`, `com.google.guava:guava:33.3.1-android`

---

## Security & Permission Audit

### Release Manifest Permissions (`android/app/src/main/AndroidManifest.xml`)
* `READ_MEDIA_AUDIO` (Android 13+ / API 33+)
* `READ_EXTERNAL_STORAGE` (`android:maxSdkVersion="32"`, Android 8–12L)
* `FOREGROUND_SERVICE` & `FOREGROUND_SERVICE_MEDIA_PLAYBACK`
* `POST_NOTIFICATIONS` (runtime request on API 33+)
* `WAKE_LOCK` (minimal `WAKE_MODE_LOCAL` held by Media3 only during active playback)

### Explicitly Removed / Absent
* `INTERNET` and `ACCESS_NETWORK_STATE` are stripped from release builds via `tools:node="remove"`.
* No `RECORD_AUDIO`, `READ_PHONE_STATE`, `ACCESS_FINE_LOCATION`, `READ_CONTACTS`, `CAMERA`, or `MANAGE_EXTERNAL_STORAGE`.
* `android:allowBackup="false"`, `android:usesCleartextTraffic="false"`, and R8 minification (`isMinifyEnabled = true`, `isShrinkResources = true`) with debug logs stripped in release (`proguard-rules.pro`).

---

## Platform Notes & Restrictions

- **Android 13/14+ Lock-Screen Media Controls:** Android enforces the system `MediaStyle` card on the lock screen and notification shade; VYBE populates full metadata, high-res artwork, seek progress, and transport actions via `MediaSession`.
- **Android 11+ Scoped Storage & `.lrc` Lyrics:** Because `READ_MEDIA_AUDIO` covers audio files rather than arbitrary `.lrc` text files in third-party folders on Android 11+, VYBE uses Android's Storage Access Framework (`ACTION_OPEN_DOCUMENT`) so users can attach local `.lrc` files cleanly without broad storage access.
- **Android Auto Testing:** Android Auto browse/search requires a compatible head unit or Google's Desktop Head Unit (`DHU`) emulator.

---

## Setup, Testing & Build Instructions

### 1. Prerequisites
- Flutter SDK (`3.50.1` / Dart `3.14.0`)
- Android SDK (API 35/36, JDK 17/21)

### 2. Install Dependencies & Generate Drift Code
```powershell
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

### 3. Run Static Analysis & Automated Tests
```powershell
flutter analyze
flutter test
```

### 4. Configure Production Release Signing (Recommended Before Public Distribution)
Generate a private upload keystore (keep outside source control; `.gitignore` already excludes `*.jks`, `*.keystore`, and `key.properties`):
```powershell
keytool -genkey -v -keystore android/vybe-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias vybe
```
Create `android/key.properties`:
```properties
storePassword=<YOUR_STORE_PASSWORD>
keyPassword=<YOUR_KEY_PASSWORD>
keyAlias=vybe
storeFile=../vybe-release.jks
```
*(If `android/key.properties` is not present, `build.gradle.kts` falls back to debug signing so local verification builds still succeed.)*

### 5. Build Release APK
Universal APK (all ABIs):
```powershell
flutter build apk --release
```
Expected output:
```text
build/app/outputs/flutter-apk/app-release.apk
```
Optional smaller per-ABI APKs for sharing (e.g. `arm64-v8a` for modern phones):
```powershell
flutter build apk --release --split-per-abi
```

### 6. Install Directly on an Android Device
Via USB (`adb`):
```powershell
adb install -r build/app/outputs/flutter-apk/app-release.apk
```
Or copy `app-release.apk` to your phone and open it to install.

---

## Verification Status
- `flutter analyze`: **0 issues**
- `flutter test`: **18/18 unit & widget tests passed** (`database_and_library_test.dart`, `playback_models_test.dart`, `visualizer_engine_test.dart`, `lrc_parser_test.dart`, `intelligence_and_backup_test.dart`, `usage_stats_test.dart`, `widget_test.dart`)

### Real-Device Checklist (`e6b24cd40000` / Android 14 `22111317I`)
- [x] Initial audio & notification permission grant (`READ_MEDIA_AUDIO`, `POST_NOTIFICATIONS`)
- [x] MediaStore scanning & album artwork loading
- [x] Local audio playback, lock-screen & notification media controls
- [x] Real-time PCM/FFT visualizers (including 3D Tunnel, Beat Explosions, Floating Particles, GLSL Shaders)
- [x] Edge-to-edge modal sheet insets (Up Next queue, Sleep Timer, EQ, Lyrics)
- [x] Release APK (`app-release.apk`) build, merged manifest audit & direct phone install
- [ ] Bluetooth headphone AVRCP & incoming phone call audio-focus verification *(user physical device test)*
- [ ] Extended 7-day battery drain & Android Auto DHU verification *(user physical device/head-unit test)*
