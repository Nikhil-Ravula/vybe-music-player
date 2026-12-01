import 'package:vybe_music/shared/models/song_model.dart';

/// Formats milliseconds into `mm:ss` or `hh:mm:ss`.
String formatDuration(int durationMs) {
  if (durationMs <= 0) return '0:00';
  final totalSeconds = durationMs ~/ 1000;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

/// Formats byte counts cleanly for audio quality & file info displays.
String formatFileSize(int bytes) {
  if (bytes <= 0) return '0 B';
  const kb = 1024.0;
  const mb = kb * 1024;
  if (bytes >= mb) {
    return '${(bytes / mb).toStringAsFixed(1)} MB';
  }
  if (bytes >= kb) {
    return '${(bytes / kb).toStringAsFixed(0)} KB';
  }
  return '$bytes B';
}

/// Detects likely duplicate local audio files using:
/// 1. Normalized metadata (title + artist + duration within 2s)
/// 2. Exact file size + duration match
List<DuplicateGroup> detectDuplicateSongs(List<SongModel> songs) {
  if (songs.length < 2) return const [];

  final groups = <DuplicateGroup>[];
  final seenIds = <int>{};

  // Pass 1: Normalized title + artist + ~2s duration bucket
  final byMetadata = <String, List<SongModel>>{};
  for (final song in songs) {
    final normTitle = _normalizeKey(song.title);
    final normArtist = _normalizeKey(song.artist);
    if (normTitle.isEmpty) continue;
    final durationBucket = (song.durationMs / 2000).round();
    final key = '$normTitle|$normArtist|$durationBucket';
    byMetadata.putIfAbsent(key, () => []).add(song);
  }

  for (final entry in byMetadata.entries) {
    if (entry.value.length > 1) {
      groups.add(
        DuplicateGroup(
          reason: 'Matching title, artist & duration',
          songs: entry.value,
        ),
      );
      for (final s in entry.value) {
        seenIds.add(s.id);
      }
    }
  }

  // Pass 2: Exact file size + duration for files with differing tags
  final bySizeDuration = <String, List<SongModel>>{};
  for (final song in songs) {
    if (seenIds.contains(song.id) || song.sizeBytes <= 0) continue;
    final key = '${song.sizeBytes}|${song.durationMs}';
    bySizeDuration.putIfAbsent(key, () => []).add(song);
  }

  for (final entry in bySizeDuration.entries) {
    if (entry.value.length > 1) {
      groups.add(
        DuplicateGroup(
          reason: 'Identical file size & duration',
          songs: entry.value,
        ),
      );
    }
  }

  return groups;
}

String _normalizeKey(String input) {
  return input
      .toLowerCase()
      .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
      .replaceAll(RegExp(r'[^a-z0-9]'), '');
}

