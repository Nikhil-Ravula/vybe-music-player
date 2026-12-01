import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vybe_music/core/utils/library_utils.dart';
import 'package:vybe_music/data/database/app_database.dart';
import 'package:vybe_music/shared/models/song_model.dart';

SongModel _makeSong({
  required int id,
  required String title,
  String artist = 'Artist',
  String album = 'Album',
  int durationMs = 180000,
  int sizeBytes = 4096000,
  String format = 'MP3',
}) {
  return SongModel(
    id: id,
    contentUri: 'content://media/external/audio/media/$id',
    title: title,
    artist: artist,
    album: album,
    albumId: id + 100,
    durationMs: durationMs,
    dateAdded: 1700000000 + id,
    dateModified: 1700000000 + id,
    sizeBytes: sizeBytes,
    mimeType: 'audio/mpeg',
    format: format,
    folderPath: 'Music/Synthwave',
    folderName: 'Synthwave',
  );
}

void main() {
  group('AppDatabase', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test('syncScannedSongs inserts tracks and marks missing files unavailable',
        () async {
      final s1 = _makeSong(id: 1, title: 'Midnight Grid');
      final s2 = _makeSong(id: 2, title: 'Neon Horizon');

      await db.syncScannedSongs([s1, s2]);
      var available = await db.watchAvailableSongs().first;
      expect(available.map((e) => e.id), containsAll([1, 2]));

      // Second scan omits song 2 (deleted from storage).
      await db.syncScannedSongs([s1]);
      available = await db.watchAvailableSongs().first;
      expect(available.map((e) => e.id).toList(), [1]);

      // Restoring song 2 makes it available again.
      await db.syncScannedSongs([s1, s2]);
      available = await db.watchAvailableSongs().first;
      expect(available.length, 2);
    });

    test('favourites, stats, and clearListeningHistory work reliably', () async {
      final s1 = _makeSong(id: 10, title: 'Pulse');
      await db.syncScannedSongs([s1]);

      expect(await db.toggleFavourite(10), isTrue);
      var favs = await db.watchFavouriteSongs().first;
      expect(favs.single.id, 10);

      await db.recordSongPlay(10, durationListenedMs: 60000);
      await db.recordSongPlay(10, durationListenedMs: 90000);

      final mostPlayed = await db.watchMostPlayed().first;
      expect(mostPlayed.single.playCount, 2);

      await db.clearListeningHistory();
      expect(await db.watchMostPlayed().first, isEmpty);
      expect(await db.watchRecentlyPlayed().first, isEmpty);
    });

    test('playlist creation, adding, reordering, and renaming persist',
        () async {
      final s1 = _makeSong(id: 1, title: 'Alpha');
      final s2 = _makeSong(id: 2, title: 'Beta');
      await db.syncScannedSongs([s1, s2]);

      final pid = await db.createPlaylist('Night Drive');
      await db.addSongToPlaylist(pid, 1);
      await db.addSongToPlaylist(pid, 2);

      var tracks = await db.watchPlaylistSongs(pid).first;
      expect(tracks.map((e) => e.song.id).toList(), [1, 2]);

      await db.reorderPlaylistTracks(pid, [tracks[1].entryId, tracks[0].entryId]);
      tracks = await db.watchPlaylistSongs(pid).first;
      expect(tracks.map((e) => e.song.id).toList(), [2, 1]);

      await db.renamePlaylist(pid, 'Cyber Drive');
      final playlists = await db.watchPlaylists().first;
      expect(playlists.single.name, 'Cyber Drive');
      expect(playlists.single.trackCount, 2);
    });
  });

  group('LibraryUtils', () {
    test('detectDuplicateSongs catches metadata and size/duration duplicates',
        () {
      final songs = [
        _makeSong(
          id: 1,
          title: 'Starlight (Remastered)',
          artist: 'Nova',
          durationMs: 210000,
          sizeBytes: 5000000,
        ),
        _makeSong(
          id: 2,
          title: 'Starlight',
          artist: 'Nova',
          durationMs: 210400,
          sizeBytes: 6200000,
        ),
        _makeSong(
          id: 3,
          title: 'Track 03',
          artist: 'Unknown',
          durationMs: 150000,
          sizeBytes: 3456789,
        ),
        _makeSong(
          id: 4,
          title: 'Renamed Copy',
          artist: 'Different Tag',
          durationMs: 150000,
          sizeBytes: 3456789,
        ),
      ];

      final groups = detectDuplicateSongs(songs);
      expect(groups.length, 2);
    });

    test('formatDuration and formatFileSize format cleanly', () {
      expect(formatDuration(125000), '2:05');
      expect(formatDuration(3661000), '1:01:01');
      expect(formatFileSize(1572864), '1.5 MB');
    });
  });
}

