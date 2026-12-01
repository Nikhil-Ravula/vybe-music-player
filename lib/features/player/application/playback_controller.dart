import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vybe_music/core/theme/theme_controller.dart';
import 'package:vybe_music/data/database/app_database.dart';
import 'package:vybe_music/data/database/database_provider.dart';
import 'package:vybe_music/features/library/application/library_controller.dart';
import 'package:vybe_music/services/audio_playback_service.dart';
import 'package:vybe_music/shared/models/playback_models.dart';
import 'package:vybe_music/shared/models/song_model.dart';

abstract final class _PlaybackPrefKeys {
  static const crossfadeSeconds = 'vybe_crossfade_seconds';
}

/// Manages active playback state, queue orchestration, session persistence,
/// and listening stats synchronization with Drift & Media3.
class PlaybackController extends Notifier<PlaybackStateModel> {
  StreamSubscription<PlaybackStateModel>? _stateSub;
  int? _lastRecordedSongId;
  int _lastPersistTimestampMs = 0;
  bool _restoredOnce = false;

  AudioPlaybackService get _service => ref.read(audioPlaybackServiceProvider);
  AppDatabase get _db => ref.read(appDatabaseProvider);

  @override
  PlaybackStateModel build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final savedCrossfade =
        (prefs.getInt(_PlaybackPrefKeys.crossfadeSeconds) ?? 0).clamp(0, 8);

    ref.onDispose(() => _stateSub?.cancel());

    Future.microtask(() => _initialize(savedCrossfade));
    return PlaybackStateModel(crossfadeSeconds: savedCrossfade);
  }

  Future<void> _initialize(int savedCrossfade) async {
    try {
      _stateSub ??= _service.stateStream.listen(_onNativeState, onError: (_) {});

      final vol = await _service.getVolume();
      state = state.copyWith(volume: vol);

      final active = await _service.getPlaybackState();
      if (active != null && active.currentSongId != null) {
        _onNativeState(active);
        return;
      }

      if (savedCrossfade > 0) {
        await _service.setCrossfadeSeconds(savedCrossfade);
      }

      await _restoreSavedSession();
    } catch (_) {}
  }

  Future<void> _restoreSavedSession() async {
    if (_restoredOnce) return;
    _restoredOnce = true;
    try {
      final session = await _db.loadPlaybackSession();
      if (session == null || session.currentSongId == null) return;

      final available = await _db.watchAvailableSongs().first;
      if (available.isEmpty) return;

      final songMap = {for (final s in available) s.id: s};
      final rawIds = (jsonDecode(session.queueSongIdsJson) as List<dynamic>)
          .whereType<num>()
          .map((e) => e.toInt())
          .toList();
      final queueSongs = rawIds
          .map((id) => songMap[id])
          .whereType<SongModel>()
          .toList();
      if (queueSongs.isEmpty) return;

      final idx = queueSongs.indexWhere((s) => s.id == session.currentSongId);
      final safeIdx = idx >= 0 ? idx : 0;

      await _service.playQueue(
        tracks: queueSongs,
        startIndex: safeIdx,
        positionMs: session.positionMs,
        autoPlay: false,
      );
      await _service.setShuffle(session.shuffleEnabled);
      await _service.setRepeatMode(VybeRepeatMode.fromWire(session.repeatMode));
      await _service.setPlaybackSpeed(session.playbackSpeed);
    } catch (_) {}
  }

  void _onNativeState(PlaybackStateModel incoming) {
    final currentVol = state.volume;
    state = incoming.copyWith(volume: currentVol);

    final songId = incoming.currentSongId;
    if (songId != null &&
        incoming.isPlaying &&
        songId != _lastRecordedSongId) {
      _lastRecordedSongId = songId;
      _db.recordSongPlay(songId);
    }

    if (incoming.failedSongId != null) {
      _db.markSongUnavailable(incoming.failedSongId!);
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    if (songId != null && (now - _lastPersistTimestampMs > 2500 || !incoming.isPlaying)) {
      _lastPersistTimestampMs = now;
      _persistSession(incoming);
    }
  }

  Future<void> _persistSession(PlaybackStateModel s) async {
    try {
      await _db.savePlaybackSession(
        currentSongId: s.currentSongId,
        positionMs: s.positionMs,
        queueSongIdsJson: jsonEncode(s.queueSongIds),
        queueIndex: s.queueIndex,
        shuffleEnabled: s.shuffleEnabled,
        repeatMode: s.repeatMode.wireValue,
        playbackSpeed: s.playbackSpeed,
      );
    } catch (_) {}
  }

  Future<void> playSongs(
    List<SongModel> songs, {
    int startIndex = 0,
  }) async {
    if (songs.isEmpty) return;
    state = state.copyWith(clearError: true);
    await _service.playQueue(
      tracks: songs,
      startIndex: startIndex,
      autoPlay: true,
    );
  }

  Future<void> togglePlayPause() async {
    if (state.isPlaying) {
      await _service.pause();
    } else if (state.hasTrack) {
      await _service.play();
    } else {
      final songs =
          ref.read(availableSongsStreamProvider).asData?.value ?? const [];
      if (songs.isNotEmpty) {
        await playSongs(songs);
      }
    }
  }

  Future<void> seekTo(int positionMs) => _service.seekTo(positionMs);
  Future<void> skipNext() => _service.skipNext();
  Future<void> skipPrevious() => _service.skipPrevious();
  Future<void> skipToQueueIndex(int index) => _service.skipToIndex(index);

  Future<void> toggleShuffle() => _service.setShuffle(!state.shuffleEnabled);

  Future<void> cycleRepeatMode() {
    final next = switch (state.repeatMode) {
      VybeRepeatMode.off => VybeRepeatMode.all,
      VybeRepeatMode.all => VybeRepeatMode.one,
      VybeRepeatMode.one => VybeRepeatMode.off,
    };
    return _service.setRepeatMode(next);
  }

  Future<void> setPlaybackSpeed(double speed) =>
      _service.setPlaybackSpeed(speed.clamp(0.5, 2.0));

  Future<void> addNext(SongModel song) => _service.addTrackNext(song);
  Future<void> addToQueue(SongModel song) => _service.addTrackToEnd(song);
  Future<void> removeFromQueue(int index) => _service.removeFromQueue(index);

  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    await _service.moveQueueItem(oldIndex, newIndex);
  }

  Future<void> setCrossfadeSeconds(int seconds) async {
    final clamped = seconds.clamp(0, 8);
    await ref
        .read(sharedPreferencesProvider)
        .setInt(_PlaybackPrefKeys.crossfadeSeconds, clamped);
    await _service.setCrossfadeSeconds(clamped);
  }

  Future<void> setSleepTimer({int minutes = 0, bool endOfTrack = false}) =>
      _service.setSleepTimer(minutes: minutes, endOfTrack: endOfTrack);

  Future<void> cancelSleepTimer() => _service.cancelSleepTimer();

  Future<void> setEqEnabled(bool enabled) => _service.setEqEnabled(enabled);
  Future<void> setEqBandLevel(int band, int levelMb) =>
      _service.setEqBandLevel(band, levelMb);
  Future<void> applyEqPreset(String preset) => _service.applyEqPreset(preset);
  Future<void> setBassBoost(int strength) => _service.setBassBoost(strength);
  Future<void> setNormalization(bool enabled) =>
      _service.setNormalization(enabled);

  Future<void> setVolume(double normalized) async {
    final clamped = normalized.clamp(0.0, 1.0);
    state = state.copyWith(volume: clamped);
    await _service.setVolume(clamped);
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }
}

final playbackControllerProvider =
    NotifierProvider<PlaybackController, PlaybackStateModel>(
  PlaybackController.new,
);

/// Resolves the active SongModel from Drift's available songs stream.
final currentSongProvider = Provider<SongModel?>((ref) {
  final pb = ref.watch(playbackControllerProvider);
  final songs =
      ref.watch(availableSongsStreamProvider).asData?.value ?? const [];
  if (pb.currentSongId == null) return null;
  for (final s in songs) {
    if (s.id == pb.currentSongId) return s;
  }
  return null;
});

/// Resolves the ordered SongModel list in the active playback queue.
final queueSongsProvider = Provider<List<SongModel>>((ref) {
  final pb = ref.watch(playbackControllerProvider);
  final songs =
      ref.watch(availableSongsStreamProvider).asData?.value ?? const [];
  final map = {for (final s in songs) s.id: s};
  return pb.queueSongIds
      .map((id) => map[id])
      .whereType<SongModel>()
      .toList(growable: false);
});
