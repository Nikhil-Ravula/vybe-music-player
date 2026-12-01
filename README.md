<div align="center">

<img src="assets/images/vybe_logo.png" width="120" alt="VYBE Logo" />

# VYBE

**A Futuristic, Audio-Reactive, 100% Offline Android Music Player**

Built with **Flutter**, **Kotlin (AndroidX Media3)**, **Drift (SQLite)**, and **GLSL Fragment Shaders**

[![Platform](https://img.shields.io/badge/Platform-Android%208.0%2B%20(API%2026%2B)-00F0FF?style=for-the-badge&logo=android&logoColor=black)](https://developer.android.com)
[![Framework](https://img.shields.io/badge/Flutter-3.50.1-2979FF?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Media3](https://img.shields.io/badge/Engine-Media3%20ExoPlayer%201.5.1-8A2BFF?style=for-the-badge)](https://developer.android.com/media/media3)
[![Offline](https://img.shields.io/badge/Privacy-100%25%20Offline%20%7C%20No%20Internet-00E699?style=for-the-badge)](#-security--privacy-audit)

<br />

### [Download VYBE v1.0.0 APK (arm64-v8a · 22.2 MB)](releases/VYBE-v1.0.0-arm64-v8a.apk)

<sub>Direct standalone Android APK · No login · No ads · No internet permission</sub>

</div>

---

## Why VYBE?

Most mobile music players either look dated or fake their visualizers using random curves and microphone input. **VYBE** taps **raw decoded PCM audio frames** directly inside Android Media3's `DefaultAudioSink` (`TeeAudioProcessor`), runs a zero-allocation `2048`-sample Hann-windowed FFT & spectral-flux beat detector in Kotlin, and drives **GPU fragment shaders + pooled particle systems** at 60 FPS—while automatically shutting down all analysis and graphics when off-screen or when the screen locks.

---

## Feature Matrix

| Category | Capabilities |
| :--- | :--- |
| **Audio Engine** | Media3 `ExoPlayer` (MP3, FLAC, WAV, AAC/M4A, OGG, OPUS), gapless playback, equal-power crossfade (`0s–8s`), `0.5x–2.0x` playback speed, queue drag-reordering, countdown & end-of-track sleep timer, session restore |
| **Real Hardware DSP** | Native `Equalizer` (5-band sliders + 6 curated presets), `BassBoost`, and `LoudnessEnhancer` normalization bound directly to `audioSessionId` |
| **Local Library** | Scoped-storage `MediaStore` scanner (`content://` URIs, zero file copying), debounced auto-rescan, Songs / Albums / Artists / Folders / Playlists / Favourites, duplicate detection, missing-file handling |
| **Android System Integration** | Foreground `MediaLibraryService`, Android 14 `MediaStyle` lock-screen & notification controls with high-res artwork, Bluetooth/headphone buttons, audio focus, Home-Screen Widget, Android Auto browse & search |
| **Lyrics & Playlists** | Offline synchronized `.lrc` lyrics (active highlight, auto-scroll, tap-to-seek, SAF `.lrc` picker), full playlist CRUD & track reordering |
| **Offline Intelligence** | Skia album-artwork dynamic theming, Smart Playlists (*Heavy Rotation*, *Fresh Additions*, *High Energy*, *Midnight Chill*, *Lossless Vault*), local mood estimation, **7-Day Activity & Battery Insights** |
| **Data & Theme** | Pure OLED black mode, 4 neon accent presets, Battery-Saving Mode (30 FPS + reduced particles), SAF JSON local backup & restore |

---

## Real-Time PCM/FFT Visualizer Modes

> Zero fake animations. Zero microphone usage. Stops immediately when hidden, backgrounded, or screen-locked (`ACTION_SCREEN_OFF`).

| # | Visualizer Style | Rendering Pipeline | Primary Audio Drivers |
| :-: | :--- | :--- | :--- |
| 1 | **3D Circular Spectrum** | Perspective `CustomPainter` | 64 log FFT bins + Bass core |
| 2 | **Circular Bass Rings** | Harmonic `CustomPainter` | 20–250 Hz Bass + Beat impulse |
| 3 | **Particle Universe** | Pooled 3D starfield (`320` slots) | Energy speed + Treble shimmer |
| 4 | **Floating Particles** | Pooled drift + filament web | Midrange melody + Treble |
| 5 | **Frequency Spectrum Bars** | Mirrored EQ + gravity peak caps | 64 log spectrum bins |
| 6 | **Holographic Album Art** | `holographic_disc.frag` + 3D tilt | Bass scale + Mid wobble + Energy spin |
| 7 | **Dynamic Neon Waves** | **GLSL Fragment Shader** (`neon_waves.frag`) | Bass thickness + Mid harmonics + Treble |
| 8 | **3D Tunnel** | **GLSL Fragment Shader** (`tunnel_3d.frag`) | Monotonic bass/beat tunnel acceleration |
| 9 | **Beat Explosions** | Dual shockwaves + pooled burst streaks | Monotonic spectral-flux beat trigger |

---

## System Architecture

```mermaid
flowchart LR
    UI["Flutter UI & GoRouter\n(Riverpod + RepaintBoundary)"] -->|"MethodChannel / EventChannel"| Bridge["Kotlin Platform Bridge\n(Playback, Scanner, SAF, Stats)"]
    UI -->|"Binary Float64 Stream (Visible Only)"| Vis["VisualizerEngine\n(GLSL Shaders + Pooled Painters)"]
    Bridge --> DB["Drift SQLite + SharedPreferences\n(Local Metadata, Playlists, 7d Stats)"]
    Bridge --> Service["MediaLibraryService (MusicService)\nExoPlayer + Equalizer + Lock-Screen + Auto + Widget"]
    Service -->|"Decoded PCM (TeeAudioProcessor)"| FFT["FftAnalyzer.kt\n2048-pt Hann FFT + Beat Detector"]
    FFT -->|"60 / 30 Hz"| Vis
```

---

## 7-Day Activity & Battery Insights

VYBE tracks your last **7 days** of offline usage directly inside `MusicService` (`UsageTracker.kt`) and visualizes it in **Home → 7-Day Report** (or **Settings → 7-Day Usage & Battery Stats**):
* **Listening Hours:** Exact active playback duration (including background & screen-off listening) + visualizer active time.
* **Songs Played:** Daily and 7-day play counts.
* **Battery Used:** Observed Android `BatteryManager` capacity (`%`) and charge-counter (`mAh`) drops recorded strictly during active VYBE sessions on battery (charging periods excluded).

---

<details>
<summary><b>Security &amp; Privacy Audit (Click to expand)</b></summary>

### Release Permissions (`android/app/src/main/AndroidManifest.xml`)
| Permission | Purpose | Scope |
| :--- | :--- | :--- |
| `READ_MEDIA_AUDIO` | Index local audio files | Android 13+ (API 33+) |
| `READ_EXTERNAL_STORAGE` | Index local audio files | Android 8–12L (`maxSdkVersion="32"`) |
| `FOREGROUND_SERVICE` / `FOREGROUND_SERVICE_MEDIA_PLAYBACK` | Background audio playback | Android 9+ / 14+ |
| `POST_NOTIFICATIONS` | Persistent playback controls notification | Android 13+ |
| `WAKE_LOCK` | Keep CPU awake during active audio decoding | Media3 `WAKE_MODE_LOCAL` only |

### Explicitly Excluded / Stripped
* **`INTERNET` & `ACCESS_NETWORK_STATE`**: Stripped from release manifests via `tools:node="remove"`.
* **Zero sensitive access**: No `RECORD_AUDIO`, `READ_PHONE_STATE`, `ACCESS_FINE_LOCATION`, `READ_CONTACTS`, `CAMERA`, or `MANAGE_EXTERNAL_STORAGE`.
* **Hardening flags**: `android:allowBackup="false"`, `android:usesCleartextTraffic="false"`, `MediaLibrarySession` strict `content://media` URI allow-listing, streaming 5 MB backup cap & preference key allow-listing, R8 Kotlin shrinking/obfuscation (`proguard-rules.pro` keeps only manifest entrypoints and strips `Log.v/d/i`), and Dart `--obfuscate` release compilation.

</details>

<details>
<summary><b>Project Structure (Click to expand)</b></summary>

```text
vybe-music-player/
├── releases/
│   └── VYBE-v1.0.0-arm64-v8a.apk       # Ready-to-install release APK (22.2 MB)
├── assets/shaders/
│   ├── neon_waves.frag                 # Dynamic Neon Waves GLSL shader
│   ├── tunnel_3d.frag                  # 3D Tunnel GLSL shader
│   └── holographic_disc.frag           # Holographic Artwork aura GLSL shader
├── android/app/src/main/kotlin/com/vybe/music/vybe_music/
│   ├── MainActivity.kt
│   ├── audio/
│   │   ├── MusicService.kt             # MediaLibraryService, crossfade, sleep timer, Auto
│   │   ├── FftAnalyzer.kt              # 2048-pt Hann FFT & beat detector
│   │   ├── VybeAudioBufferSink.kt      # TeeAudioProcessor PCM tap
│   │   ├── AudioEffectController.kt    # Hardware Equalizer, BassBoost, LoudnessEnhancer
│   │   ├── MediaStoreScanner.kt        # Scoped-storage indexer & thumbnail loader
│   │   └── UsageTracker.kt             # 7-day listening & BatteryManager telemetry
│   ├── bridge/                         # Platform channels, permissions, SAF lyrics & backup
│   └── widget/VybeWidgetProvider.kt    # Android Home-Screen music widget
└── lib/
    ├── core/                           # Theme, artwork extractor, routes, LRC & library utils
    ├── data/database/                  # Drift SQLite schema & reactive queries
    ├── features/                       # home, library, player, visualizer, playlists, lyrics, stats, settings
    ├── services/                       # Playback, scanner, lyrics, mood, backup, usage stats
    └── shared/                         # GlassCard, ArtworkImage, SongTile, MiniPlayer, NavShell
```

</details>

---

## Build & Installation from Source

### 1. Install Dependencies & Generate Database Code
```powershell
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

### 2. Run Static Analysis & Tests
```powershell
flutter analyze
flutter test
```
*Current status: **0 analyzer issues · 18/18 unit & widget tests passing**.*

### 3. Optional: Configure Production Keystore Signing
Before public distribution, create `android/vybe-release.jks` and `android/key.properties` (both are already excluded by `.gitignore`):
```powershell
keytool -genkey -v -keystore android/vybe-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias vybe
```
```properties
storePassword=<YOUR_STORE_PASSWORD>
keyPassword=<YOUR_KEY_PASSWORD>
keyAlias=vybe
storeFile=../vybe-release.jks
```

### 4. Build & Install APK
```powershell
# Universal APK (all ABIs)
flutter build apk --release

# Or smaller per-ABI obfuscated APKs (recommended for sharing)
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/app/outputs/symbols

# Install via USB (ADB)
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

---

## Platform Notes & Verification

* **Verified on Hardware:** Android 14 physical device — MediaStore scanning, artwork caching, lock-screen & notification controls, real-time PCM/FFT visualizers, edge-to-edge modal sheets, 7-day insights, and release APK installation.
* **Android 13/14+ Lock Screen:** Uses the OS-enforced `MediaStyle` lock-screen & notification media card fed by VYBE's `MediaSession` metadata and high-res artwork.
* **Android 11+ `.lrc` Lyrics:** Uses Storage Access Framework (`ACTION_OPEN_DOCUMENT`) to load local `.lrc` files without requesting broad storage permissions.
* **Pending Manual Hardware Checks:** Bluetooth AVRCP/call-focus stress testing, extended multi-day battery telemetry, and Android Auto Desktop Head Unit (`DHU`) verification.
