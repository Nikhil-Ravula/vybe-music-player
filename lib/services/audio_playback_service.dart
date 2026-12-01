import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vybe_music/shared/models/playback_models.dart';
import 'package:vybe_music/shared/models/song_model.dart';

/// Platform bridge to Android Media3 MusicService & AudioEffectController.
class AudioPlaybackService {
  static const _channel = MethodChannel('com.vybe.music/playback');
  static const _stateChannel = EventChannel('com.vybe.music/playback_state');

  Stream<PlaybackStateModel> get stateStream {
    return _stateChannel.receiveBroadcastStream().map((event) {
      if (event is Map<Object?, Object?>) {
        return _parseState(event);
      }
      return const PlaybackStateModel();
    });
  }

  Future<void> playQueue({
    required List<SongModel> tracks,
    int startIndex = 0,
    int positionMs = 0,
    bool autoPlay = true,
  }) async {
    if (tracks.isEmpty) return;
    await _channel.invokeMethod<void>('playQueue', {
      'tracks': tracks.map(songToNativeMap).toList(),
      'startIndex': startIndex,
      'positionMs': positionMs,
      'autoPlay': autoPlay,
    });
  }

  Future<void> play() => _channel.invokeMethod<void>('play');
  Future<void> pause() => _channel.invokeMethod<void>('pause');
  Future<void> seekTo(int positionMs) =>
      _channel.invokeMethod<void>('seekTo', {'positionMs': positionMs});
  Future<void> skipNext() => _channel.invokeMethod<void>('skipNext');
  Future<void> skipPrevious() => _channel.invokeMethod<void>('skipPrevious');
  Future<void> skipToIndex(int index) =>
      _channel.invokeMethod<void>('skipToIndex', {'index': index});

  Future<void> setShuffle(bool enabled) =>
      _channel.invokeMethod<void>('setShuffle', {'enabled': enabled});

  Future<void> setRepeatMode(VybeRepeatMode mode) =>
      _channel.invokeMethod<void>('setRepeatMode', {'mode': mode.wireValue});

  Future<void> setPlaybackSpeed(double speed) =>
      _channel.invokeMethod<void>('setPlaybackSpeed', {'speed': speed});

  Future<void> addTrackNext(SongModel song) =>
      _channel.invokeMethod<void>('addTrackNext', {'track': songToNativeMap(song)});

  Future<void> addTrackToEnd(SongModel song) =>
      _channel.invokeMethod<void>('addTrackToEnd', {'track': songToNativeMap(song)});

  Future<void> removeFromQueue(int index) =>
      _channel.invokeMethod<void>('removeFromQueue', {'index': index});

  Future<void> moveQueueItem(int oldIndex, int newIndex) =>
      _channel.invokeMethod<void>('moveQueueItem', {
        'oldIndex': oldIndex,
        'newIndex': newIndex,
      });

  Future<void> setCrossfadeSeconds(int seconds) =>
      _channel.invokeMethod<void>('setCrossfadeSeconds', {'seconds': seconds});

  Future<void> setSleepTimer({int minutes = 0, bool endOfTrack = false}) =>
      _channel.invokeMethod<void>('setSleepTimer', {
        'minutes': minutes,
        'endOfTrack': endOfTrack,
      });

  Future<void> cancelSleepTimer() =>
      _channel.invokeMethod<void>('cancelSleepTimer');

  Future<void> setEqEnabled(bool enabled) =>
      _channel.invokeMethod<void>('setEqEnabled', {'enabled': enabled});

  Future<void> setEqBandLevel(int band, int levelMb) =>
      _channel.invokeMethod<void>('setEqBandLevel', {
        'band': band,
        'levelMb': levelMb,
      });

  Future<void> applyEqPreset(String preset) =>
      _channel.invokeMethod<void>('applyEqPreset', {'preset': preset});

  Future<void> setBassBoost(int strength) =>
      _channel.invokeMethod<void>('setBassBoost', {'strength': strength});

  Future<void> setNormalization(bool enabled) =>
      _channel.invokeMethod<void>('setNormalization', {'enabled': enabled});

  Future<double> getVolume() async {
    try {
      return (await _channel.invokeMethod<double>('getVolume')) ?? 0.7;
    } catch (_) {
      return 0.7;
    }
  }

  Future<void> setVolume(double volume) async {
    try {
      await _channel.invokeMethod<void>('setVolume', {'volume': volume});
    } catch (_) {}
  }

  Future<PlaybackStateModel?> getPlaybackState() async {
    try {
      final raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('getPlaybackState');
      return raw != null ? _parseState(raw) : null;
    } catch (_) {
      return null;
    }
  }

  PlaybackStateModel _parseState(Map<Object?, Object?> raw) {
    final queueRaw = raw['queueSongIds'] as List<Object?>? ?? const [];
    final queueIds = queueRaw
        .whereType<num>()
        .map((n) => n.toInt())
        .toList(growable: false);

    return PlaybackStateModel(
      isPlaying: raw['isPlaying'] as bool? ?? false,
      currentSongId: (raw['currentSongId'] as num?)?.toInt(),
      queueSongIds: queueIds,
      queueIndex: (raw['queueIndex'] as num?)?.toInt() ?? 0,
      positionMs: (raw['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (raw['durationMs'] as num?)?.toInt() ?? 0,
      shuffleEnabled: raw['shuffleEnabled'] as bool? ?? false,
      repeatMode: VybeRepeatMode.fromWire(raw['repeatMode'] as String?),
      playbackSpeed: (raw['playbackSpeed'] as num?)?.toDouble() ?? 1.0,
      crossfadeSeconds: (raw['crossfadeSeconds'] as num?)?.toInt() ?? 0,
      sleepTimerRemainingMs:
          (raw['sleepTimerRemainingMs'] as num?)?.toInt() ?? 0,
      sleepAfterCurrentTrack: raw['sleepAfterCurrentTrack'] as bool? ?? false,
      sampleRate: (raw['sampleRate'] as num?)?.toInt() ?? 44100,
      channelCount: (raw['channelCount'] as num?)?.toInt() ?? 2,
      eqState: AudioEffectsState.fromMap(
        raw['eqState'] as Map<Object?, Object?>?,
      ),
      errorMessage: raw['errorMessage'] as String?,
      failedSongId: (raw['failedSongId'] as num?)?.toInt(),
    );
  }
}

final audioPlaybackServiceProvider = Provider<AudioPlaybackService>((ref) {
  return AudioPlaybackService();
});

