import 'package:vybe_music/shared/models/song_model.dart';

enum VybeMood {
  energetic('Energetic Pulse', 0.85),
  bassDrive('Night Drive', 0.72),
  melodic('Melodic Focus', 0.52),
  chill('Ambient Chill', 0.30);

  const VybeMood(this.label, this.defaultEnergy);
  final String label;
  final double defaultEnergy;
}

class SmartPlaylistModel {
  const SmartPlaylistModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.songs,
  });

  final String id;
  final String title;
  final String subtitle;
  final List<SongModel> songs;
}

class ListeningStatsSummary {
  const ListeningStatsSummary({
    required this.totalTracks,
    required this.totalLibraryDurationMs,
    required this.totalPlays,
    required this.topArtist,
    required this.topFormat,
    required this.losslessCount,
  });

  final int totalTracks;
  final int totalLibraryDurationMs;
  final int totalPlays;
  final String topArtist;
  final String topFormat;
  final int losslessCount;
}

/// Pure offline local mood, energy, smart playlist, and recommendation engine.
abstract final class MoodAnalyzerService {
  static ({String mood, double energy}) estimateMood(SongModel song) {
    if (song.moodTag != null && song.energyScore != null) {
      return (mood: song.moodTag!, energy: song.energyScore!);
    }

    final text = '${song.title} ${song.album} ${song.folderName}'.toLowerCase();
    var score = 0.50;

    if (RegExp(r'remix|club|edm|bass|party|trap|rock|metal|phonk|gym|workout|dance|beat')
        .hasMatch(text)) {
      score += 0.32;
    }
    if (RegExp(r'chill|ambient|lofi|lo-fi|sleep|calm|acoustic|piano|mantra|chant|meditation|slow')
        .hasMatch(text)) {
      score -= 0.28;
    }
    if (song.durationMs > 0 && song.durationMs < 210_000) {
      score += 0.08;
    } else if (song.durationMs > 360_000) {
      score -= 0.10;
    }
    if ((song.bitrate ?? 0) >= 256_000) {
      score += 0.04;
    }

    final clamped = score.clamp(0.15, 0.96);
    final mood = switch (clamped) {
      >= 0.72 => VybeMood.energetic.label,
      >= 0.56 => VybeMood.bassDrive.label,
      >= 0.40 => VybeMood.melodic.label,
      _ => VybeMood.chill.label,
    };

    return (mood: mood, energy: clamped);
  }

  static List<SmartPlaylistModel> buildSmartPlaylists(List<SongModel> songs) {
    if (songs.isEmpty) return const [];

    final heavyRotation = [...songs.where((s) => s.playCount > 0)]
      ..sort((a, b) => b.playCount.compareTo(a.playCount));

    final freshAdditions = [...songs]
      ..sort((a, b) => b.dateAdded.compareTo(a.dateAdded));

    final energetic = <SongModel>[];
    final chill = <SongModel>[];
    final lossless = <SongModel>[];

    for (final s in songs) {
      final est = estimateMood(s);
      if (est.energy >= 0.68) {
        energetic.add(s);
      } else if (est.energy <= 0.44) {
        chill.add(s);
      }
      if (s.format == 'FLAC' || s.format == 'WAV' || s.format == 'ALAC') {
        lossless.add(s);
      }
    }

    return [
      if (heavyRotation.isNotEmpty)
        SmartPlaylistModel(
          id: 'smart_heavy',
          title: 'Heavy Rotation',
          subtitle: 'Your most played local tracks',
          songs: heavyRotation.take(30).toList(),
        ),
      SmartPlaylistModel(
        id: 'smart_fresh',
        title: 'Fresh Additions',
        subtitle: 'Newest tracks on your device',
        songs: freshAdditions.take(30).toList(),
      ),
      if (energetic.isNotEmpty)
        SmartPlaylistModel(
          id: 'smart_energy',
          title: 'High Energy Pulse',
          subtitle: 'Upbeat & rhythmic tracks',
          songs: energetic.take(35).toList(),
        ),
      if (chill.isNotEmpty)
        SmartPlaylistModel(
          id: 'smart_chill',
          title: 'Midnight Chill',
          subtitle: 'Calm, ambient & acoustic vibes',
          songs: chill.take(35).toList(),
        ),
      if (lossless.isNotEmpty)
        SmartPlaylistModel(
          id: 'smart_lossless',
          title: 'Lossless Vault',
          subtitle: 'FLAC & WAV studio quality',
          songs: lossless,
        ),
    ];
  }

  static List<SongModel> buildRecommendations({
    required List<SongModel> allSongs,
    required List<SongModel> recentlyPlayed,
  }) {
    if (allSongs.isEmpty) return const [];
    if (recentlyPlayed.isEmpty) {
      return allSongs.take(10).toList();
    }

    final recentIds = recentlyPlayed.take(6).map((s) => s.id).toSet();
    final preferredArtists = recentlyPlayed.map((s) => s.artist).toSet();
    final preferredFolders = recentlyPlayed.map((s) => s.folderPath).toSet();
    final avgEnergy = recentlyPlayed
            .map((s) => estimateMood(s).energy)
            .reduce((a, b) => a + b) /
        recentlyPlayed.length;

    final scored = <({SongModel song, double score})>[];
    for (final s in allSongs) {
      if (recentIds.contains(s.id)) continue;
      var score = 0.0;
      if (preferredArtists.contains(s.artist)) score += 2.2;
      if (preferredFolders.contains(s.folderPath)) score += 1.4;
      if (s.isFavourite) score += 1.2;
      final energyDiff = (estimateMood(s).energy - avgEnergy).abs();
      score += (1.0 - energyDiff) * 1.5;
      if (score > 1.2) {
        scored.add((song: s, score: score));
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(12).map((e) => e.song).toList();
  }

  static ListeningStatsSummary computeStats(List<SongModel> songs) {
    var totalDur = 0;
    var totalPlays = 0;
    var lossless = 0;
    final artistPlays = <String, int>{};
    final formatCounts = <String, int>{};

    for (final s in songs) {
      totalDur += s.durationMs;
      totalPlays += s.playCount;
      if (s.format == 'FLAC' || s.format == 'WAV' || s.format == 'ALAC') {
        lossless++;
      }
      artistPlays[s.artist] = (artistPlays[s.artist] ?? 0) + (s.playCount + 1);
      formatCounts[s.format] = (formatCounts[s.format] ?? 0) + 1;
    }

    String topArtist = '—';
    var bestArtistScore = -1;
    for (final e in artistPlays.entries) {
      if (e.value > bestArtistScore) {
        bestArtistScore = e.value;
        topArtist = e.key;
      }
    }

    String topFormat = '—';
    var bestFormatCount = -1;
    for (final e in formatCounts.entries) {
      if (e.value > bestFormatCount) {
        bestFormatCount = e.value;
        topFormat = e.key;
      }
    }

    return ListeningStatsSummary(
      totalTracks: songs.length,
      totalLibraryDurationMs: totalDur,
      totalPlays: totalPlays,
      topArtist: topArtist,
      topFormat: topFormat,
      losslessCount: lossless,
    );
  }
}

