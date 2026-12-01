import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vybe_music/core/utils/library_utils.dart';
import 'package:vybe_music/data/database/app_database.dart';
import 'package:vybe_music/data/database/database_provider.dart';
import 'package:vybe_music/services/music_scanner_service.dart';
import 'package:vybe_music/shared/models/song_model.dart';

class LibraryFilterState {
  const LibraryFilterState({
    this.searchQuery = '',
    this.sortField = LibrarySortField.title,
    this.sortAscending = true,
    this.formatFilter,
    this.permissionStatus = AudioPermissionStatus.unknown,
    this.isScanning = false,
    this.errorMessage,
    this.lastScanCount,
  });

  final String searchQuery;
  final LibrarySortField sortField;
  final bool sortAscending;
  final String? formatFilter;
  final AudioPermissionStatus permissionStatus;
  final bool isScanning;
  final String? errorMessage;
  final int? lastScanCount;

  LibraryFilterState copyWith({
    String? searchQuery,
    LibrarySortField? sortField,
    bool? sortAscending,
    String? formatFilter,
    bool clearFormatFilter = false,
    AudioPermissionStatus? permissionStatus,
    bool? isScanning,
    String? errorMessage,
    bool clearError = false,
    int? lastScanCount,
  }) {
    return LibraryFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      sortField: sortField ?? this.sortField,
      sortAscending: sortAscending ?? this.sortAscending,
      formatFilter:
          clearFormatFilter ? null : (formatFilter ?? this.formatFilter),
      permissionStatus: permissionStatus ?? this.permissionStatus,
      isScanning: isScanning ?? this.isScanning,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastScanCount: lastScanCount ?? this.lastScanCount,
    );
  }
}

class LibraryController extends Notifier<LibraryFilterState> {
  StreamSubscription<void>? _mediaChangeSub;

  AppDatabase get _db => ref.read(appDatabaseProvider);
  MusicScannerService get _scanner => ref.read(musicScannerServiceProvider);

  @override
  LibraryFilterState build() {
    ref.onDispose(() => _mediaChangeSub?.cancel());
    Future.microtask(initialize);
    return const LibraryFilterState();
  }

  Future<void> initialize() async {
    final status = await _scanner.checkAudioPermission();
    state = state.copyWith(permissionStatus: status);
    if (status == AudioPermissionStatus.granted) {
      _listenToMediaChanges();
      await rescanLibrary();
    }
  }

  Future<void> requestPermissionAndScan() async {
    final status = await _scanner.requestAudioPermission();
    state = state.copyWith(permissionStatus: status, clearError: true);
    if (status == AudioPermissionStatus.granted) {
      await _scanner.requestNotificationPermission();
      _listenToMediaChanges();
      await rescanLibrary();
    }
  }

  Future<void> openAppSettings() => _scanner.openAppSettings();

  void _listenToMediaChanges() {
    _mediaChangeSub ??= _scanner.mediaChanges.listen((_) {
      if (!state.isScanning) {
        rescanLibrary();
      }
    }, onError: (_) {});
  }

  Future<void> rescanLibrary() async {
    if (state.isScanning) return;
    state = state.copyWith(isScanning: true, clearError: true);
    try {
      final hasPerm = await _scanner.checkAudioPermission();
      if (hasPerm != AudioPermissionStatus.granted) {
        state = state.copyWith(
          permissionStatus: hasPerm,
          isScanning: false,
        );
        return;
      }

      final scanned = await _scanner.scanLocalMusic();
      await _db.syncScannedSongs(scanned);
      state = state.copyWith(
        permissionStatus: AudioPermissionStatus.granted,
        isScanning: false,
        lastScanCount: scanned.length,
      );
    } catch (e) {
      state = state.copyWith(
        isScanning: false,
        errorMessage: 'Library scan failed: $e',
      );
    }
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setSort(LibrarySortField field, {bool? ascending}) {
    final nextAsc = ascending ??
        (state.sortField == field
            ? !state.sortAscending
            : field != LibrarySortField.dateAdded &&
                field != LibrarySortField.playCount);
    state = state.copyWith(sortField: field, sortAscending: nextAsc);
  }

  void setFormatFilter(String? format) {
    if (format == null || format == state.formatFilter) {
      state = state.copyWith(clearFormatFilter: true);
    } else {
      state = state.copyWith(formatFilter: format);
    }
  }

  Future<void> toggleFavourite(int songId) => _db.toggleFavourite(songId);

  Future<void> clearHistory() => _db.clearListeningHistory();
}

final libraryControllerProvider =
    NotifierProvider<LibraryController, LibraryFilterState>(
  LibraryController.new,
);

/// Raw live stream of all available local songs from Drift.
final availableSongsStreamProvider = StreamProvider<List<SongModel>>((ref) {
  return ref.watch(appDatabaseProvider).watchAvailableSongs();
});

final favouriteSongsStreamProvider = StreamProvider<List<SongModel>>((ref) {
  return ref.watch(appDatabaseProvider).watchFavouriteSongs();
});

final recentlyPlayedStreamProvider = StreamProvider<List<SongModel>>((ref) {
  return ref.watch(appDatabaseProvider).watchRecentlyPlayed();
});

final mostPlayedStreamProvider = StreamProvider<List<SongModel>>((ref) {
  return ref.watch(appDatabaseProvider).watchMostPlayed();
});

final playlistsStreamProvider = StreamProvider<List<PlaylistSummary>>((ref) {
  return ref.watch(appDatabaseProvider).watchPlaylists();
});

/// Filtered and sorted songs according to user search, format, and sort criteria.
final filteredSongsProvider = Provider<List<SongModel>>((ref) {
  final songsAsync = ref.watch(availableSongsStreamProvider);
  final filter = ref.watch(libraryControllerProvider);
  final songs = songsAsync.asData?.value ?? const <SongModel>[];

  final query = filter.searchQuery.trim().toLowerCase();
  final filtered = songs.where((song) {
    if (filter.formatFilter != null && song.format != filter.formatFilter) {
      return false;
    }
    if (query.isEmpty) return true;
    return song.title.toLowerCase().contains(query) ||
        song.artist.toLowerCase().contains(query) ||
        song.album.toLowerCase().contains(query) ||
        song.folderName.toLowerCase().contains(query);
  }).toList();

  filtered.sort((a, b) {
    final cmp = switch (filter.sortField) {
      LibrarySortField.title =>
        a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      LibrarySortField.artist =>
        a.artist.toLowerCase().compareTo(b.artist.toLowerCase()),
      LibrarySortField.album =>
        a.album.toLowerCase().compareTo(b.album.toLowerCase()),
      LibrarySortField.dateAdded => a.dateAdded.compareTo(b.dateAdded),
      LibrarySortField.duration => a.durationMs.compareTo(b.durationMs),
      LibrarySortField.playCount => a.playCount.compareTo(b.playCount),
    };
    return filter.sortAscending ? cmp : -cmp;
  });

  return filtered;
});

final recentlyAddedSongsProvider = Provider<List<SongModel>>((ref) {
  final songs =
      ref.watch(availableSongsStreamProvider).asData?.value ?? const [];
  final sorted = [...songs]..sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
  return sorted.take(20).toList();
});

final availableFormatsProvider = Provider<List<String>>((ref) {
  final songs =
      ref.watch(availableSongsStreamProvider).asData?.value ?? const [];
  final formats = songs.map((s) => s.format).toSet().toList()..sort();
  return formats;
});

final albumGroupsProvider = Provider<List<AlbumGroup>>((ref) {
  final songs = ref.watch(filteredSongsProvider);
  final map = <String, List<SongModel>>{};
  for (final s in songs) {
    final key = '${s.album}::${s.albumId ?? s.artist}';
    map.putIfAbsent(key, () => []).add(s);
  }
  final groups = map.values.map((list) {
    list.sort((a, b) => a.trackNumber.compareTo(b.trackNumber));
    return AlbumGroup(
      name: list.first.album,
      artist: list.first.artist,
      albumId: list.first.albumId,
      songs: list,
    );
  }).toList();
  groups.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return groups;
});

final artistGroupsProvider = Provider<List<ArtistGroup>>((ref) {
  final songs = ref.watch(filteredSongsProvider);
  final map = <String, List<SongModel>>{};
  for (final s in songs) {
    map.putIfAbsent(s.artist, () => []).add(s);
  }
  final groups = map.entries.map((e) {
    final albumCount = e.value.map((s) => s.album).toSet().length;
    return ArtistGroup(
      name: e.key,
      songs: e.value,
      albumCount: albumCount,
    );
  }).toList();
  groups.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return groups;
});

final folderGroupsProvider = Provider<List<FolderGroup>>((ref) {
  final songs = ref.watch(filteredSongsProvider);
  final map = <String, List<SongModel>>{};
  for (final s in songs) {
    map.putIfAbsent(s.folderPath, () => []).add(s);
  }
  final groups = map.entries.map((e) {
    return FolderGroup(
      path: e.key,
      name: e.value.first.folderName,
      songs: e.value,
    );
  }).toList();
  groups.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return groups;
});

final duplicateGroupsProvider = Provider<List<DuplicateGroup>>((ref) {
  final songs =
      ref.watch(availableSongsStreamProvider).asData?.value ?? const [];
  return detectDuplicateSongs(songs);
});

