import 'package:drift/drift.dart';

/// Cached MediaStore audio metadata references (never copies audio files).
class Songs extends Table {
  IntColumn get id => integer()();
  TextColumn get contentUri => text()();
  TextColumn get title => text()();
  TextColumn get artist => text()();
  TextColumn get album => text()();
  IntColumn get albumId => integer().nullable()();
  IntColumn get durationMs => integer()();
  IntColumn get trackNumber => integer().withDefault(const Constant(0))();
  IntColumn get year => integer().withDefault(const Constant(0))();
  IntColumn get dateAdded => integer()();
  IntColumn get dateModified => integer()();
  IntColumn get sizeBytes => integer()();
  TextColumn get mimeType => text()();
  TextColumn get format => text()();
  IntColumn get bitrate => integer().nullable()();
  IntColumn get sampleRate => integer().nullable()();
  TextColumn get folderPath => text()();
  TextColumn get folderName => text()();
  BoolColumn get isAvailable => boolean().withDefault(const Constant(true))();
  TextColumn get moodTag => text().nullable()();
  RealColumn get energyScore => real().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Locally starred/favourite song IDs.
class Favourites extends Table {
  IntColumn get songId => integer()();
  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {songId};
}

/// User-created and smart playlists stored locally.
class Playlists extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get isSmart => boolean().withDefault(const Constant(false))();
  TextColumn get smartRule => text().nullable()();
}

/// Ordered tracks belonging to a playlist.
class PlaylistTracks extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get playlistId => integer().references(
        Playlists,
        #id,
        onDelete: KeyAction.cascade,
      )();
  IntColumn get songId => integer()();
  IntColumn get position => integer()();
  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();
}

/// Aggregate play count and last-played timestamp per song.
class SongStats extends Table {
  IntColumn get songId => integer()();
  IntColumn get playCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastPlayedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {songId};
}

/// Chronological listening log for history & offline recommendations.
class ListeningHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get songId => integer()();
  DateTimeColumn get playedAt => dateTime().withDefault(currentDateAndTime)();
  IntColumn get durationListenedMs => integer().withDefault(const Constant(0))();
}

/// Persisted playback queue & position for process-recreation restoration.
class PlaybackSessionState extends Table {
  IntColumn get id => integer()();
  IntColumn get currentSongId => integer().nullable()();
  IntColumn get positionMs => integer().withDefault(const Constant(0))();
  TextColumn get queueSongIdsJson => text().withDefault(const Constant('[]'))();
  IntColumn get queueIndex => integer().withDefault(const Constant(0))();
  BoolColumn get shuffleEnabled => boolean().withDefault(const Constant(false))();
  TextColumn get repeatMode => text().withDefault(const Constant('off'))();
  RealColumn get playbackSpeed => real().withDefault(const Constant(1.0))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Locally cached or SAF-attached `.lrc` lyrics per songId.
class SongLyrics extends Table {
  IntColumn get songId => integer()();
  TextColumn get rawLrc => text()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {songId};
}

