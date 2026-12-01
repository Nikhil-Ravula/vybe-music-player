/// Domain model representing an indexed local audio track referenced by MediaStore URI.
class SongModel {
  const SongModel({
    required this.id,
    required this.contentUri,
    required this.title,
    required this.artist,
    required this.album,
    this.albumId,
    required this.durationMs,
    this.trackNumber = 0,
    this.year = 0,
    required this.dateAdded,
    required this.dateModified,
    required this.sizeBytes,
    required this.mimeType,
    required this.format,
    this.bitrate,
    this.sampleRate,
    required this.folderPath,
    required this.folderName,
    this.isAvailable = true,
    this.isFavourite = false,
    this.playCount = 0,
    this.moodTag,
    this.energyScore,
  });

  final int id;
  final String contentUri;
  final String title;
  final String artist;
  final String album;
  final int? albumId;
  final int durationMs;
  final int trackNumber;
  final int year;
  final int dateAdded;
  final int dateModified;
  final int sizeBytes;
  final String mimeType;
  final String format;
  final int? bitrate;
  final int? sampleRate;
  final String folderPath;
  final String folderName;
  final bool isAvailable;
  final bool isFavourite;
  final int playCount;
  final String? moodTag;
  final double? energyScore;

  SongModel copyWith({
    bool? isAvailable,
    bool? isFavourite,
    int? playCount,
    String? moodTag,
    double? energyScore,
  }) {
    return SongModel(
      id: id,
      contentUri: contentUri,
      title: title,
      artist: artist,
      album: album,
      albumId: albumId,
      durationMs: durationMs,
      trackNumber: trackNumber,
      year: year,
      dateAdded: dateAdded,
      dateModified: dateModified,
      sizeBytes: sizeBytes,
      mimeType: mimeType,
      format: format,
      bitrate: bitrate,
      sampleRate: sampleRate,
      folderPath: folderPath,
      folderName: folderName,
      isAvailable: isAvailable ?? this.isAvailable,
      isFavourite: isFavourite ?? this.isFavourite,
      playCount: playCount ?? this.playCount,
      moodTag: moodTag ?? this.moodTag,
      energyScore: energyScore ?? this.energyScore,
    );
  }
}

class AlbumGroup {
  const AlbumGroup({
    required this.name,
    required this.artist,
    this.albumId,
    required this.songs,
  });

  final String name;
  final String artist;
  final int? albumId;
  final List<SongModel> songs;

  int get songCount => songs.length;
  int get totalDurationMs =>
      songs.fold(0, (sum, song) => sum + song.durationMs);
}

class ArtistGroup {
  const ArtistGroup({
    required this.name,
    required this.songs,
    required this.albumCount,
  });

  final String name;
  final List<SongModel> songs;
  final int albumCount;
}

class FolderGroup {
  const FolderGroup({
    required this.path,
    required this.name,
    required this.songs,
  });

  final String path;
  final String name;
  final List<SongModel> songs;
}

class PlaylistSummary {
  const PlaylistSummary({
    required this.id,
    required this.name,
    required this.trackCount,
    required this.createdAt,
    required this.updatedAt,
    this.isSmart = false,
    this.smartRule,
  });

  final int id;
  final String name;
  final int trackCount;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isSmart;
  final String? smartRule;
}

enum LibrarySortField {
  title('Title (A-Z)'),
  artist('Artist'),
  album('Album'),
  dateAdded('Recently Added'),
  duration('Duration'),
  playCount('Most Played');

  const LibrarySortField(this.label);
  final String label;
}

class DuplicateGroup {
  const DuplicateGroup({
    required this.reason,
    required this.songs,
  });

  final String reason;
  final List<SongModel> songs;
}

