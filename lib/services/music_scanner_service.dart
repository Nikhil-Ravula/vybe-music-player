import 'dart:collection';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vybe_music/shared/models/song_model.dart';

enum AudioPermissionStatus {
  unknown,
  granted,
  denied,
  permanentlyDenied,
}

/// Bridges VYBE's native Android MediaStore scanner, runtime permissions,
/// and bounded LRU album-art cache.
class MusicScannerService {
  static const _channel = MethodChannel('com.vybe.music/core');
  static const _mediaChangesChannel = EventChannel('com.vybe.music/media_changes');
  static const int _maxArtCacheEntries = 350;

  final LinkedHashMap<int, Uint8List?> _artCache = LinkedHashMap();
  final Map<int, Future<Uint8List?>> _inFlightArt = {};

  bool hasCachedAlbumArt(int songId, int? albumId) =>
      _artCache.containsKey(albumId ?? songId);

  Uint8List? getCachedAlbumArt(int songId, int? albumId) {
    final key = albumId ?? songId;
    if (!_artCache.containsKey(key)) return null;
    final bytes = _artCache.remove(key);
    _artCache[key] = bytes;
    return bytes;
  }

  Stream<void> get mediaChanges =>
      _mediaChangesChannel.receiveBroadcastStream().map((_) {});

  Future<AudioPermissionStatus> checkAudioPermission() async {
    try {
      final granted =
          await _channel.invokeMethod<bool>('hasAudioPermission') ?? false;
      return granted
          ? AudioPermissionStatus.granted
          : AudioPermissionStatus.denied;
    } on PlatformException {
      return AudioPermissionStatus.unknown;
    } on MissingPluginException {
      return AudioPermissionStatus.unknown;
    }
  }

  Future<AudioPermissionStatus> requestAudioPermission() async {
    try {
      final result =
          await _channel.invokeMethod<String>('requestAudioPermission');
      return switch (result) {
        'granted' => AudioPermissionStatus.granted,
        'permanentlyDenied' => AudioPermissionStatus.permanentlyDenied,
        _ => AudioPermissionStatus.denied,
      };
    } on PlatformException {
      return AudioPermissionStatus.denied;
    } on MissingPluginException {
      return AudioPermissionStatus.unknown;
    }
  }

  Future<bool> hasNotificationPermission() async {
    try {
      return await _channel.invokeMethod<bool>('hasNotificationPermission') ??
          true;
    } catch (_) {
      return true;
    }
  }

  Future<void> requestNotificationPermission() async {
    try {
      await _channel.invokeMethod<String>('requestNotificationPermission');
    } catch (_) {}
  }

  Future<void> openAppSettings() async {
    try {
      await _channel.invokeMethod<void>('openAppSettings');
    } catch (_) {}
  }

  Future<List<SongModel>> scanLocalMusic() async {
    final rawList =
        await _channel.invokeListMethod<Map<Object?, Object?>>('scanLocalMusic');
    if (rawList == null) return const [];

    final songs = <SongModel>[];
    for (final raw in rawList) {
      final id = (raw['id'] as num?)?.toInt();
      final contentUri = raw['contentUri'] as String?;
      if (id == null || contentUri == null || contentUri.isEmpty) continue;

      songs.add(
        SongModel(
          id: id,
          contentUri: contentUri,
          title: (raw['title'] as String?) ?? 'Untitled Track',
          artist: (raw['artist'] as String?) ?? 'Unknown Artist',
          album: (raw['album'] as String?) ?? 'Unknown Album',
          albumId: (raw['albumId'] as num?)?.toInt(),
          durationMs: (raw['durationMs'] as num?)?.toInt() ?? 0,
          trackNumber: (raw['trackNumber'] as num?)?.toInt() ?? 0,
          year: (raw['year'] as num?)?.toInt() ?? 0,
          dateAdded: (raw['dateAdded'] as num?)?.toInt() ?? 0,
          dateModified: (raw['dateModified'] as num?)?.toInt() ?? 0,
          sizeBytes: (raw['sizeBytes'] as num?)?.toInt() ?? 0,
          mimeType: (raw['mimeType'] as String?) ?? 'audio/*',
          format: (raw['format'] as String?) ?? 'AUDIO',
          bitrate: (raw['bitrate'] as num?)?.toInt(),
          sampleRate: (raw['sampleRate'] as num?)?.toInt(),
          folderPath: (raw['folderPath'] as String?) ?? 'Music',
          folderName: (raw['folderName'] as String?) ?? 'Music',
        ),
      );
    }
    return songs;
  }

  Future<bool> checkUriReadable(String contentUri) async {
    try {
      return await _channel.invokeMethod<bool>('checkUriReadable', {
            'contentUri': contentUri,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Loads album art bytes with deduplicated in-flight requests and bounded LRU caching.
  Future<Uint8List?> getAlbumArt(int songId, int? albumId) {
    final cacheKey = albumId ?? songId;
    if (_artCache.containsKey(cacheKey)) {
      final cached = _artCache.remove(cacheKey);
      _artCache[cacheKey] = cached;
      return Future.value(cached);
    }

    final existing = _inFlightArt[cacheKey];
    if (existing != null) return existing;

    final future = _fetchAlbumArt(songId, albumId, cacheKey);
    _inFlightArt[cacheKey] = future;
    return future;
  }

  Future<Uint8List?> _fetchAlbumArt(
    int songId,
    int? albumId,
    int cacheKey,
  ) async {
    try {
      final bytes = await _channel.invokeMethod<Uint8List>('getAlbumArt', {
        'songId': songId,
        'albumId': albumId,
      });
      if (_artCache.length >= _maxArtCacheEntries) {
        _artCache.remove(_artCache.keys.first);
      }
      _artCache[cacheKey] = bytes;
      return bytes;
    } catch (_) {
      return null;
    } finally {
      _inFlightArt.remove(cacheKey);
    }
  }
}

final musicScannerServiceProvider = Provider<MusicScannerService>((ref) {
  return MusicScannerService();
});
