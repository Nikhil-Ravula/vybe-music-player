import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vybe_music/core/utils/lrc_parser.dart';
import 'package:vybe_music/data/database/app_database.dart';
import 'package:vybe_music/data/database/database_provider.dart';
import 'package:vybe_music/shared/models/song_model.dart';

/// Loads and caches local synchronized `.lrc` lyrics offline via Drift
/// and Android Storage Access Framework / sidecar lookup.
class LyricsService {
  LyricsService(this._db);

  static const _channel = MethodChannel('com.vybe.music/core');
  final AppDatabase _db;

  Future<ParsedLyrics> loadForSong(SongModel song) async {
    final cached = await _db.getLyricsForSong(song.id);
    if (cached != null && cached.trim().isNotEmpty) {
      return parseLrcContent(cached);
    }

    try {
      final sidecar = await _channel.invokeMethod<String>('findSidecarLrc', {
        'contentUri': song.contentUri,
      });
      if (sidecar != null && sidecar.trim().isNotEmpty) {
        await _db.saveLyricsForSong(song.id, sidecar);
        return parseLrcContent(sidecar);
      }
    } catch (_) {}

    return const ParsedLyrics(lines: [], isSynced: false);
  }

  Future<ParsedLyrics?> pickAndAttachLrc(int songId) async {
    try {
      final raw = await _channel.invokeMethod<String>('pickLrcFile');
      if (raw == null || raw.trim().isEmpty) return null;
      await _db.saveLyricsForSong(songId, raw);
      return parseLrcContent(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearForSong(int songId) => _db.deleteLyricsForSong(songId);
}

final lyricsServiceProvider = Provider<LyricsService>((ref) {
  return LyricsService(ref.watch(appDatabaseProvider));
});

