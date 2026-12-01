import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:vybe_music/data/database/tables.dart';
import 'package:vybe_music/shared/models/song_model.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Songs,
    Favourites,
    Playlists,
    PlaylistTracks,
    SongStats,
    ListeningHistory,
    PlaybackSessionState,
    SongLyrics,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(songLyrics);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  static LazyDatabase _openConnection() {
    return LazyDatabase(() async {
      final dir = await getApplicationDocumentsDirectory();
      final file = File(p.join(dir.path, 'vybe_library.sqlite'));
      return NativeDatabase.createInBackground(file);
    });
  }

  /// Synchronizes scanned MediaStore songs with the local Drift cache.
  /// Tracks missing from the new scan are flagged `isAvailable = false`
  /// rather than deleted outright so playlists & stats degrade gracefully.
  Future<void> syncScannedSongs(List<SongModel> scanned) async {
    await transaction(() async {
      final scannedIds = <int>{};
      final companions = <SongsCompanion>[];

      for (final song in scanned) {
        scannedIds.add(song.id);
        companions.add(
          SongsCompanion(
            id: Value(song.id),
            contentUri: Value(song.contentUri),
            title: Value(song.title),
            artist: Value(song.artist),
            album: Value(song.album),
            albumId: Value(song.albumId),
            durationMs: Value(song.durationMs),
            trackNumber: Value(song.trackNumber),
            year: Value(song.year),
            dateAdded: Value(song.dateAdded),
            dateModified: Value(song.dateModified),
            sizeBytes: Value(song.sizeBytes),
            mimeType: Value(song.mimeType),
            format: Value(song.format),
            bitrate: Value(song.bitrate),
            sampleRate: Value(song.sampleRate),
            folderPath: Value(song.folderPath),
            folderName: Value(song.folderName),
            isAvailable: const Value(true),
          ),
        );
      }

      if (companions.isNotEmpty) {
        await batch((b) {
          b.insertAllOnConflictUpdate(songs, companions);
        });
      }

      final existingRows = await select(songs).get();
      final missingIds = existingRows
          .where((row) => !scannedIds.contains(row.id) && row.isAvailable)
          .map((row) => row.id)
          .toList();

      if (missingIds.isNotEmpty) {
        await (update(songs)..where((t) => t.id.isIn(missingIds)))
            .write(const SongsCompanion(isAvailable: Value(false)));
      }
    });
  }

  /// Marks a single song unavailable when playback detects a deleted/corrupted file.
  Future<void> markSongUnavailable(int songId) async {
    await (update(songs)..where((t) => t.id.equals(songId)))
        .write(const SongsCompanion(isAvailable: Value(false)));
  }

  /// Streams all currently available songs joined with favourite & playCount metadata.
  Stream<List<SongModel>> watchAvailableSongs() {
    final query = customSelect(
      '''
      SELECT s.*,
             CASE WHEN f.song_id IS NOT NULL THEN 1 ELSE 0 END AS is_fav,
             COALESCE(st.play_count, 0) AS play_cnt
      FROM songs s
      LEFT JOIN favourites f ON f.song_id = s.id
      LEFT JOIN song_stats st ON st.song_id = s.id
      WHERE s.is_available = 1
      ORDER BY s.title COLLATE NOCASE ASC
      ''',
      readsFrom: {songs, favourites, songStats},
    );

    return query.watch().map((rows) => rows.map(_mapSongRow).toList());
  }

  /// Streams favourite songs in most-recently-favourited order.
  Stream<List<SongModel>> watchFavouriteSongs() {
    final query = customSelect(
      '''
      SELECT s.*,
             1 AS is_fav,
             COALESCE(st.play_count, 0) AS play_cnt
      FROM favourites f
      INNER JOIN songs s ON s.id = f.song_id
      LEFT JOIN song_stats st ON st.song_id = s.id
      WHERE s.is_available = 1
      ORDER BY f.added_at DESC
      ''',
      readsFrom: {songs, favourites, songStats},
    );

    return query.watch().map((rows) => rows.map(_mapSongRow).toList());
  }

  /// Streams recently played distinct tracks ordered by lastPlayedAt desc.
  Stream<List<SongModel>> watchRecentlyPlayed({int limit = 20}) {
    final query = customSelect(
      '''
      SELECT s.*,
             CASE WHEN f.song_id IS NOT NULL THEN 1 ELSE 0 END AS is_fav,
             st.play_count AS play_cnt
      FROM song_stats st
      INNER JOIN songs s ON s.id = st.song_id
      LEFT JOIN favourites f ON f.song_id = s.id
      WHERE s.is_available = 1
      ORDER BY st.last_played_at DESC
      LIMIT ?
      ''',
      variables: [Variable.withInt(limit)],
      readsFrom: {songs, favourites, songStats},
    );

    return query.watch().map((rows) => rows.map(_mapSongRow).toList());
  }

  /// Streams most played tracks ordered by playCount desc.
  Stream<List<SongModel>> watchMostPlayed({int limit = 20}) {
    final query = customSelect(
      '''
      SELECT s.*,
             CASE WHEN f.song_id IS NOT NULL THEN 1 ELSE 0 END AS is_fav,
             st.play_count AS play_cnt
      FROM song_stats st
      INNER JOIN songs s ON s.id = st.song_id
      LEFT JOIN favourites f ON f.song_id = s.id
      WHERE s.is_available = 1 AND st.play_count > 0
      ORDER BY st.play_count DESC, st.last_played_at DESC
      LIMIT ?
      ''',
      variables: [Variable.withInt(limit)],
      readsFrom: {songs, favourites, songStats},
    );

    return query.watch().map((rows) => rows.map(_mapSongRow).toList());
  }

  Future<bool> toggleFavourite(int songId) async {
    final existing = await (select(favourites)
          ..where((t) => t.songId.equals(songId)))
        .getSingleOrNull();
    if (existing != null) {
      await (delete(favourites)..where((t) => t.songId.equals(songId))).go();
      return false;
    } else {
      await into(favourites).insert(
        FavouritesCompanion(
          songId: Value(songId),
          addedAt: Value(DateTime.now()),
        ),
      );
      return true;
    }
  }

  Future<void> recordSongPlay(int songId, {int durationListenedMs = 0}) async {
    final now = DateTime.now();
    await transaction(() async {
      final existing = await (select(songStats)
            ..where((t) => t.songId.equals(songId)))
          .getSingleOrNull();
      if (existing == null) {
        await into(songStats).insert(
          SongStatsCompanion(
            songId: Value(songId),
            playCount: const Value(1),
            lastPlayedAt: Value(now),
          ),
        );
      } else {
        await (update(songStats)..where((t) => t.songId.equals(songId))).write(
          SongStatsCompanion(
            playCount: Value(existing.playCount + 1),
            lastPlayedAt: Value(now),
          ),
        );
      }

      await into(listeningHistory).insert(
        ListeningHistoryCompanion(
          songId: Value(songId),
          playedAt: Value(now),
          durationListenedMs: Value(durationListenedMs),
        ),
      );
    });
  }

  Future<void> clearListeningHistory() async {
    await transaction(() async {
      await delete(listeningHistory).go();
      await delete(songStats).go();
    });
  }

  // --- Playlists ---

  Stream<List<PlaylistSummary>> watchPlaylists() {
    final query = customSelect(
      '''
      SELECT p.id, p.name, p.created_at, p.updated_at, p.is_smart, p.smart_rule,
             COUNT(pt.id) AS track_count
      FROM playlists p
      LEFT JOIN playlist_tracks pt ON pt.playlist_id = p.id
      GROUP BY p.id
      ORDER BY p.is_smart DESC, p.updated_at DESC
      ''',
      readsFrom: {playlists, playlistTracks},
    );

    return query.watch().map((rows) {
      return rows.map((row) {
        return PlaylistSummary(
          id: row.read<int>('id'),
          name: row.read<String>('name'),
          trackCount: row.read<int>('track_count'),
          createdAt: row.read<DateTime>('created_at'),
          updatedAt: row.read<DateTime>('updated_at'),
          isSmart: row.read<bool>('is_smart'),
          smartRule: row.readNullable<String>('smart_rule'),
        );
      }).toList();
    });
  }

  Future<int> createPlaylist(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Playlist name cannot be empty.');
    }
    final now = DateTime.now();
    return into(playlists).insert(
      PlaylistsCompanion(
        name: Value(trimmed),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> renamePlaylist(int playlistId, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Playlist name cannot be empty.');
    }
    await (update(playlists)..where((t) => t.id.equals(playlistId))).write(
      PlaylistsCompanion(
        name: Value(trimmed),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> deletePlaylist(int playlistId) async {
    await (delete(playlists)..where((t) => t.id.equals(playlistId))).go();
  }

  Future<void> addSongToPlaylist(int playlistId, int songId) async {
    await transaction(() async {
      final existing = await (select(playlistTracks)
            ..where((t) => t.playlistId.equals(playlistId)))
          .get();
      final nextPos = existing.isEmpty
          ? 0
          : existing.map((e) => e.position).reduce((a, b) => a > b ? a : b) + 1;

      await into(playlistTracks).insert(
        PlaylistTracksCompanion(
          playlistId: Value(playlistId),
          songId: Value(songId),
          position: Value(nextPos),
          addedAt: Value(DateTime.now()),
        ),
      );
      await (update(playlists)..where((t) => t.id.equals(playlistId)))
          .write(PlaylistsCompanion(updatedAt: Value(DateTime.now())));
    });
  }

  Future<void> removeTrackFromPlaylist(int playlistId, int trackEntryId) async {
    await transaction(() async {
      await (delete(playlistTracks)
            ..where(
              (t) =>
                  t.playlistId.equals(playlistId) & t.id.equals(trackEntryId),
            ))
          .go();
      await (update(playlists)..where((t) => t.id.equals(playlistId)))
          .write(PlaylistsCompanion(updatedAt: Value(DateTime.now())));
    });
  }

  Future<void> reorderPlaylistTracks(
    int playlistId,
    List<int> orderedTrackEntryIds,
  ) async {
    await transaction(() async {
      for (var i = 0; i < orderedTrackEntryIds.length; i++) {
        await (update(playlistTracks)
              ..where(
                (t) =>
                    t.playlistId.equals(playlistId) &
                    t.id.equals(orderedTrackEntryIds[i]),
              ))
            .write(PlaylistTracksCompanion(position: Value(i)));
      }
      await (update(playlists)..where((t) => t.id.equals(playlistId)))
          .write(PlaylistsCompanion(updatedAt: Value(DateTime.now())));
    });
  }

  Stream<List<({int entryId, SongModel song})>> watchPlaylistSongs(
    int playlistId,
  ) {
    final query = customSelect(
      '''
      SELECT pt.id AS entry_id,
             s.*,
             CASE WHEN f.song_id IS NOT NULL THEN 1 ELSE 0 END AS is_fav,
             COALESCE(st.play_count, 0) AS play_cnt
      FROM playlist_tracks pt
      INNER JOIN songs s ON s.id = pt.song_id
      LEFT JOIN favourites f ON f.song_id = s.id
      LEFT JOIN song_stats st ON st.song_id = s.id
      WHERE pt.playlist_id = ? AND s.is_available = 1
      ORDER BY pt.position ASC
      ''',
      variables: [Variable.withInt(playlistId)],
      readsFrom: {playlistTracks, songs, favourites, songStats},
    );

    return query.watch().map((rows) {
      return rows
          .map(
            (row) => (
              entryId: row.read<int>('entry_id'),
              song: _mapSongRow(row),
            ),
          )
          .toList();
    });
  }

  // --- Playback Session Persistence ---

  Future<void> savePlaybackSession({
    int? currentSongId,
    required int positionMs,
    required String queueSongIdsJson,
    required int queueIndex,
    required bool shuffleEnabled,
    required String repeatMode,
    required double playbackSpeed,
  }) async {
    await into(playbackSessionState).insertOnConflictUpdate(
      PlaybackSessionStateCompanion(
        id: const Value(1),
        currentSongId: Value(currentSongId),
        positionMs: Value(positionMs),
        queueSongIdsJson: Value(queueSongIdsJson),
        queueIndex: Value(queueIndex),
        shuffleEnabled: Value(shuffleEnabled),
        repeatMode: Value(repeatMode),
        playbackSpeed: Value(playbackSpeed),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<PlaybackSessionStateData?> loadPlaybackSession() {
    return (select(playbackSessionState)..where((t) => t.id.equals(1)))
        .getSingleOrNull();
  }

  Future<void> updateSongMood(int songId, String moodTag, double energy) async {
    await (update(songs)..where((t) => t.id.equals(songId))).write(
      SongsCompanion(
        moodTag: Value(moodTag),
        energyScore: Value(energy),
      ),
    );
  }

  Future<String?> getLyricsForSong(int songId) async {
    final row = await (select(songLyrics)..where((t) => t.songId.equals(songId)))
        .getSingleOrNull();
    return row?.rawLrc;
  }

  Future<void> saveLyricsForSong(int songId, String rawLrc) async {
    await into(songLyrics).insertOnConflictUpdate(
      SongLyricsCompanion(
        songId: Value(songId),
        rawLrc: Value(rawLrc),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> deleteLyricsForSong(int songId) async {
    await (delete(songLyrics)..where((t) => t.songId.equals(songId))).go();
  }

  SongModel _mapSongRow(QueryRow row) {
    return SongModel(
      id: row.read<int>('id'),
      contentUri: row.read<String>('content_uri'),
      title: row.read<String>('title'),
      artist: row.read<String>('artist'),
      album: row.read<String>('album'),
      albumId: row.readNullable<int>('album_id'),
      durationMs: row.read<int>('duration_ms'),
      trackNumber: row.read<int>('track_number'),
      year: row.read<int>('year'),
      dateAdded: row.read<int>('date_added'),
      dateModified: row.read<int>('date_modified'),
      sizeBytes: row.read<int>('size_bytes'),
      mimeType: row.read<String>('mime_type'),
      format: row.read<String>('format'),
      bitrate: row.readNullable<int>('bitrate'),
      sampleRate: row.readNullable<int>('sample_rate'),
      folderPath: row.read<String>('folder_path'),
      folderName: row.read<String>('folder_name'),
      isAvailable: row.read<bool>('is_available'),
      isFavourite: row.read<int>('is_fav') == 1,
      playCount: row.read<int>('play_cnt'),
      moodTag: row.readNullable<String>('mood_tag'),
      energyScore: row.readNullable<double>('energy_score'),
    );
  }
}

