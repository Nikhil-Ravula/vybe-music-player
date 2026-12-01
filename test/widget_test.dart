import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vybe_music/app.dart';
import 'package:vybe_music/core/theme/theme_controller.dart';
import 'package:vybe_music/data/database/app_database.dart';
import 'package:vybe_music/data/database/database_provider.dart';
import 'package:vybe_music/features/library/application/library_controller.dart';
import 'package:vybe_music/services/audio_playback_service.dart';
import 'package:vybe_music/services/music_scanner_service.dart';
import 'package:vybe_music/shared/models/playback_models.dart';
import 'package:vybe_music/shared/models/song_model.dart';

class _FakeAudioPlaybackService extends AudioPlaybackService {
  @override
  Stream<PlaybackStateModel> get stateStream => const Stream.empty();

  @override
  Future<double> getVolume() async => 0.7;

  @override
  Future<PlaybackStateModel?> getPlaybackState() async => null;

  @override
  Future<void> setCrossfadeSeconds(int seconds) async {}
}

class _FakeMusicScannerService extends MusicScannerService {
  @override
  Stream<void> get mediaChanges => const Stream.empty();

  @override
  Future<AudioPermissionStatus> checkAudioPermission() async =>
      AudioPermissionStatus.granted;

  @override
  Future<List<SongModel>> scanLocalMusic() async => const [];

  @override
  Future<Uint8List?> getAlbumArt(int songId, int? albumId) async => null;
}

void main() {
  testWidgets(
      'VYBE boots into Home, switches tabs, updates theme prefs, and opens Now Playing',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final fakeScanner = _FakeMusicScannerService();
    final fakePlayback = _FakeAudioPlaybackService();
    final testDb = AppDatabase(NativeDatabase.memory());

    const sampleSong = SongModel(
      id: 1,
      contentUri: 'content://media/external/audio/media/1',
      title: 'Neon Drift',
      artist: 'VYBE Synth',
      album: 'Midnight Grid',
      durationMs: 195000,
      dateAdded: 1700000000,
      dateModified: 1700000000,
      sizeBytes: 4200000,
      mimeType: 'audio/mpeg',
      format: 'MP3',
      folderPath: 'Music/Synth',
      folderName: 'Synth',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(testDb),
          musicScannerServiceProvider.overrideWithValue(fakeScanner),
          audioPlaybackServiceProvider.overrideWithValue(fakePlayback),
          availableSongsStreamProvider.overrideWith(
            (ref) => Stream.value([sampleSong]),
          ),
          favouriteSongsStreamProvider.overrideWith(
            (ref) => Stream.value(const []),
          ),
          recentlyPlayedStreamProvider.overrideWith(
            (ref) => Stream.value(const []),
          ),
          mostPlayedStreamProvider.overrideWith(
            (ref) => Stream.value(const []),
          ),
          playlistsStreamProvider.overrideWith(
            (ref) => Stream.value(const []),
          ),
        ],
        child: const VybeApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('VYBE'), findsOneWidget);
    expect(find.text('1 Local Tracks Indexed'), findsOneWidget);

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.text('Music Library'), findsOneWidget);
    expect(find.text('Neon Drift'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Accent Color Preset'), findsOneWidget);

    await tester.tap(find.text('Cyber Violet'));
    await tester.pumpAndSettle();
    expect(prefs.getString('vybe_theme_accent_preset'), 'cyberViolet');

    // Scroll ListView upward so Battery-Saving Mode sits clear of the floating mini-player.
    await tester.drag(find.byType(ListView), const Offset(0, -250));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Battery-Saving Mode'));
    await tester.pumpAndSettle();
    expect(prefs.getBool('vybe_battery_saving_mode'), isTrue);

    // Open Now Playing from mini-player and verify clean layout.
    await tester.tap(find.text('Ready for Local Audio'));
    await tester.pumpAndSettle();
    expect(find.text('NOW PLAYING'), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);

    // Unmount and close DB outside FakeAsync cleanly.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.runAsync(testDb.close);
  });
}
