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
    const allowedStringPrefs = {
      'vybe_theme_accent_preset',
      'vybe_vis_style',
    };
    const allowedBoolPrefs = {
      'vybe_theme_pure_oled',
      'vybe_theme_dynamic_art',
      'vybe_battery_saving_mode',
      'vybe_intelligent_features_enabled',
    };

    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map<String, dynamic> || decoded['app'] != 'VYBE') {
      throw const FormatException('Invalid VYBE backup file.');
    }

    var favCount = 0;
    var plCount = 0;

    await _db.transaction(() async {
      final rawFavs = decoded['favourites'] as List<dynamic>? ?? const [];
      for (final id in rawFavs.whereType<num>().take(50000)) {
        final sid = id.toInt();
        if (sid <= 0) continue;
        await _db.into(_db.favourites).insertOnConflictUpdate(
              FavouritesCompanion(
                songId: Value(sid),
                addedAt: Value(DateTime.now()),
              ),
            );
        favCount++;
      }

      final rawPlaylists = decoded['playlists'] as List<dynamic>? ?? const [];
      for (final item in rawPlaylists.take(500)) {
        if (item is! Map<String, dynamic>) continue;
        final rawName = (item['name'] as String?)?.trim();
        if (rawName == null || rawName.isEmpty) continue;
        final name = rawName.length > 120 ? rawName.substring(0, 120) : rawName;
        final pid = await _db.createPlaylist(name);
        final songIds = item['songIds'] as List<dynamic>? ?? const [];
        for (final sid in songIds.whereType<num>().take(10000)) {
          final idInt = sid.toInt();
          if (idInt > 0) await _db.addSongToPlaylist(pid, idInt);
        }
        plCount++;
      }

      final rawStats = decoded['songStats'] as List<dynamic>? ?? const [];
      for (final item in rawStats.take(50000)) {
        if (item is! Map<String, dynamic>) continue;
        final sid = (item['songId'] as num?)?.toInt();
        final cnt = (item['playCount'] as num?)?.toInt();
        final ts = (item['lastPlayedAtMs'] as num?)?.toInt();
        if (sid == null || cnt == null || ts == null || sid <= 0) continue;
        final safeCount = cnt.clamp(0, 1000000);
        final safeTs = ts.clamp(0, 8640000000000000);
        await _db.into(_db.songStats).insertOnConflictUpdate(
              SongStatsCompanion(
                songId: Value(sid),
                playCount: Value(safeCount),
                lastPlayedAt: Value(DateTime.fromMillisecondsSinceEpoch(safeTs)),
              ),
            );
      }

      final rawLyrics = decoded['lyrics'] as List<dynamic>? ?? const [];
      for (final item in rawLyrics.take(20000)) {
        if (item is! Map<String, dynamic>) continue;
        final sid = (item['songId'] as num?)?.toInt();
        final rawLrc = item['rawLrc'] as String?;
        if (sid == null ||
            sid <= 0 ||
            rawLrc == null ||
            rawLrc.isEmpty ||
            rawLrc.length > 524288) {
          continue;
        }
        await _db.saveLyricsForSong(sid, rawLrc);
      }
    });

    final prefs = decoded['preferences'] as Map<String, dynamic>?;
    if (prefs != null) {
      for (final entry in prefs.entries) {
        final key = entry.key;
        final v = entry.value;
        if (allowedStringPrefs.contains(key) && v is String && v.length <= 64) {
          await _prefs.setString(key, v);
        } else if (allowedBoolPrefs.contains(key) && v is bool) {
          await _prefs.setBool(key, v);
        } else if (key == 'vybe_animation_intensity' && v is num) {
          await _prefs.setDouble(key, v.toDouble().clamp(0.25, 1.5));
        } else if (key == 'vybe_vis_sensitivity' && v is num) {
          await _prefs.setDouble(key, v.toDouble().clamp(0.5, 2.0));
        } else if (key == 'vybe_crossfade_seconds' && v is num) {
          await _prefs.setInt(key, v.toInt().clamp(0, 8));
        }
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

