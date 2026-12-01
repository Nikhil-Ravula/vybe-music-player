import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vybe_music/data/database/app_database.dart';
import 'package:vybe_music/services/backup_service.dart';
import 'package:vybe_music/services/mood_analyzer_service.dart';
import 'package:vybe_music/shared/models/song_model.dart';

SongModel _song({
  required int id,
  required String title,
  String artist = 'Artist',
  String format = 'MP3',
  int durationMs = 200000,
  int playCount = 0,
  bool fav = false,
}) {
  return SongModel(
    id: id,
    contentUri: 'content://media/external/audio/media/$id',
    title: title,
    artist: artist,
    album: 'Album $id',
    durationMs: durationMs,
    dateAdded: 1700000000 + id,
    dateModified: 1700000000 + id,
    sizeBytes: 5000000,
    mimeType: 'audio/mpeg',
    format: format,
    folderPath: 'Music/Test',
    folderName: 'Test',
    playCount: playCount,
    isFavourite: fav,
  );
}

void main() {
  group('MoodAnalyzerService', () {
    test('estimates moods, builds smart playlists, and computes stats offline',
        () {
      final songs = [
        _song(id: 1, title: 'Bass Trap Remix', format: 'FLAC', playCount: 8),
        _song(
          id: 2,
          title: 'Ambient Sleep Piano',
          durationMs: 420000,
          format: 'MP3',
          playCount: 2,
        ),
        _song(id: 3, title: 'Midnight Drive', artist: 'Nova', fav: true),
      ];

      expect(MoodAnalyzerService.estimateMood(songs[0]).energy, greaterThan(0.7));
      expect(MoodAnalyzerService.estimateMood(songs[1]).energy, lessThan(0.45));

      final smart = MoodAnalyzerService.buildSmartPlaylists(songs);
      expect(smart.any((p) => p.id == 'smart_heavy'), isTrue);
      expect(smart.any((p) => p.id == 'smart_lossless'), isTrue);
      expect(smart.any((p) => p.id == 'smart_chill'), isTrue);

      final stats = MoodAnalyzerService.computeStats(songs);
      expect(stats.totalTracks, 3);
      expect(stats.totalPlays, 10);
      expect(stats.losslessCount, 1);

      final recs = MoodAnalyzerService.buildRecommendations(
        allSongs: songs,
        recentlyPlayed: [songs[0]],
      );
      expect(recs.any((s) => s.id == 1), isFalse);
    });
  });

  group('BackupService', () {
    test('exports and restores favourites, playlists, stats, and prefs',
        () async {
      SharedPreferences.setMockInitialValues({
        'vybe_theme_accent_preset': 'cyberViolet',
      });
      final prefs = await SharedPreferences.getInstance();
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final sourceDb = AppDatabase(NativeDatabase.memory());
      final targetDb = AppDatabase(NativeDatabase.memory());

      final s1 = _song(id: 101, title: 'Track One');
      final s2 = _song(id: 102, title: 'Track Two');
      await sourceDb.syncScannedSongs([s1, s2]);
      await targetDb.syncScannedSongs([s1, s2]);

      await sourceDb.toggleFavourite(101);
      final pid = await sourceDb.createPlaylist('Synth Mix');
      await sourceDb.addSongToPlaylist(pid, 101);
      await sourceDb.addSongToPlaylist(pid, 102);
      await sourceDb.recordSongPlay(102);
      await sourceDb.saveLyricsForSong(101, '[00:01.00]Hello');

      final exporter = BackupService(sourceDb, prefs);
      final jsonStr = await exporter.buildBackupJson();

      await prefs.clear();
      final importer = BackupService(targetDb, prefs);
      final res = await importer.restoreFromJson(jsonStr);

      expect(res.favouritesRestored, 1);
      expect(res.playlistsRestored, 1);
      expect(prefs.getString('vybe_theme_accent_preset'), 'cyberViolet');

      final restoredPlaylists = await targetDb.watchPlaylists().first;
      expect(restoredPlaylists.single.name, 'Synth Mix');
      expect(restoredPlaylists.single.trackCount, 2);
      expect(await targetDb.getLyricsForSong(101), '[00:01.00]Hello');

      // Security check: unknown keys & invalid numeric ranges are ignored/clamped
      final crafted = '''
      {
        "app": "VYBE",
        "favourites": [-5, 102],
        "playlists": [],
        "songStats": [{"songId": 102, "playCount": 99999999, "lastPlayedAtMs": -999}],
        "lyrics": [],
        "preferences": {
          "evil_injected_key": "pwned",
          "vybe_crossfade_seconds": 999,
          "vybe_vis_sensitivity": 50.0
        }
      }
      ''';
      await importer.restoreFromJson(crafted);
      expect(prefs.containsKey('evil_injected_key'), isFalse);
      expect(prefs.getInt('vybe_crossfade_seconds'), 8);
      expect(prefs.getDouble('vybe_vis_sensitivity'), 2.0);

      await sourceDb.close();
      await targetDb.close();
    });
  });
}

