import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vybe_music/core/theme/theme_controller.dart';
import 'package:vybe_music/data/database/app_database.dart';
import 'package:vybe_music/data/database/database_provider.dart';

/// Exports and restores VYBE local metadata, favourites, playlists, stats,
/// attached lyrics, and preferences via Android SAF JSON documents.
class BackupService {
  BackupService(this._db, this._prefs);

  static const _channel = MethodChannel('com.vybe.music/core');
  final AppDatabase _db;
  final SharedPreferences _prefs;

  Future<String> buildBackupJson() async {
    final favs = await _db.select(_db.favourites).get();
    final pls = await _db.select(_db.playlists).get();
    final plTracks = await _db.select(_db.playlistTracks).get();
    final stats = await _db.select(_db.songStats).get();
    final lyrics = await _db.select(_db.songLyrics).get();

    final tracksByPlaylist = <int, List<PlaylistTrack>>{};
    for (final t in plTracks) {
      tracksByPlaylist.putIfAbsent(t.playlistId, () => []).add(t);
    }

    final playlistPayload = pls.map((p) {
      final list = tracksByPlaylist[p.id] ?? <PlaylistTrack>[];
      list.sort((a, b) => a.position.compareTo(b.position));
      return {
        'name': p.name,
        'songIds': list.map((e) => e.songId).toList(),
      };
    }).toList();

    final prefsMap = <String, Object?>{
      'vybe_theme_accent_preset': _prefs.getString('vybe_theme_accent_preset'),
      'vybe_theme_pure_oled': _prefs.getBool('vybe_theme_pure_oled'),
      'vybe_theme_dynamic_art': _prefs.getBool('vybe_theme_dynamic_art'),
      'vybe_battery_saving_mode': _prefs.getBool('vybe_battery_saving_mode'),
      'vybe_animation_intensity': _prefs.getDouble('vybe_animation_intensity'),
      'vybe_vis_style': _prefs.getString('vybe_vis_style'),
      'vybe_vis_sensitivity': _prefs.getDouble('vybe_vis_sensitivity'),
      'vybe_crossfade_seconds': _prefs.getInt('vybe_crossfade_seconds'),
      'vybe_intelligent_features_enabled':
          _prefs.getBool('vybe_intelligent_features_enabled'),
    };

    final payload = {
      'app': 'VYBE',
      'backupVersion': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'favourites': favs.map((f) => f.songId).toList(),
      'playlists': playlistPayload,
      'songStats': stats
          .map(
            (s) => {
              'songId': s.songId,
              'playCount': s.playCount,
              'lastPlayedAtMs': s.lastPlayedAt.millisecondsSinceEpoch,
            },
          )
          .toList(),
      'lyrics': lyrics
          .map((l) => {'songId': l.songId, 'rawLrc': l.rawLrc})
          .toList(),
      'preferences': prefsMap,
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<bool> exportBackup() async {
    final jsonStr = await buildBackupJson();
    final saved = await _channel.invokeMethod<bool>('exportBackupJson', {
      'json': jsonStr,
    });
    return saved ?? false;
  }

  Future<({int playlistsRestored, int favouritesRestored})?> importBackup() async {
    final jsonStr = await _channel.invokeMethod<String>('importBackupJson');
    if (jsonStr == null || jsonStr.trim().isEmpty) return null;
    return restoreFromJson(jsonStr);
  }

  Future<({int playlistsRestored, int favouritesRestored})> restoreFromJson(
    String jsonStr,
  ) async {
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map<String, dynamic> || decoded['app'] != 'VYBE') {
      throw const FormatException('Invalid VYBE backup file.');
    }

    var favCount = 0;
    var plCount = 0;

    await _db.transaction(() async {
      final rawFavs = decoded['favourites'] as List<dynamic>? ?? const [];
      for (final id in rawFavs.whereType<num>()) {
        await _db.into(_db.favourites).insertOnConflictUpdate(
              FavouritesCompanion(
                songId: Value(id.toInt()),
                addedAt: Value(DateTime.now()),
              ),
            );
        favCount++;
      }

      final rawPlaylists = decoded['playlists'] as List<dynamic>? ?? const [];
      for (final item in rawPlaylists) {
        if (item is! Map<String, dynamic>) continue;
        final name = (item['name'] as String?)?.trim();
        if (name == null || name.isEmpty) continue;
        final pid = await _db.createPlaylist(name);
        final songIds = item['songIds'] as List<dynamic>? ?? const [];
        for (final sid in songIds.whereType<num>()) {
          await _db.addSongToPlaylist(pid, sid.toInt());
        }
        plCount++;
      }

      final rawStats = decoded['songStats'] as List<dynamic>? ?? const [];
      for (final item in rawStats) {
        if (item is! Map<String, dynamic>) continue;
        final sid = (item['songId'] as num?)?.toInt();
        final cnt = (item['playCount'] as num?)?.toInt();
        final ts = (item['lastPlayedAtMs'] as num?)?.toInt();
        if (sid == null || cnt == null || ts == null) continue;
        await _db.into(_db.songStats).insertOnConflictUpdate(
              SongStatsCompanion(
                songId: Value(sid),
                playCount: Value(cnt),
                lastPlayedAt: Value(DateTime.fromMillisecondsSinceEpoch(ts)),
              ),
            );
      }

      final rawLyrics = decoded['lyrics'] as List<dynamic>? ?? const [];
      for (final item in rawLyrics) {
        if (item is! Map<String, dynamic>) continue;
        final sid = (item['songId'] as num?)?.toInt();
        final rawLrc = item['rawLrc'] as String?;
        if (sid == null || rawLrc == null || rawLrc.isEmpty) continue;
        await _db.saveLyricsForSong(sid, rawLrc);
      }
    });

    final prefs = decoded['preferences'] as Map<String, dynamic>?;
    if (prefs != null) {
      for (final entry in prefs.entries) {
        final v = entry.value;
        if (v is String) await _prefs.setString(entry.key, v);
        if (v is bool) await _prefs.setBool(entry.key, v);
        if (v is double) await _prefs.setDouble(entry.key, v);
        if (v is int) await _prefs.setInt(entry.key, v);
      }
    }

    return (playlistsRestored: plCount, favouritesRestored: favCount);
  }
}

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(
    ref.watch(appDatabaseProvider),
    ref.watch(sharedPreferencesProvider),
  );
});

