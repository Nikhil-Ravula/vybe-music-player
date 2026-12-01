import 'package:vybe_music/shared/models/song_model.dart';

enum VybeRepeatMode {
  off('off', 'Repeat Off'),
  all('all', 'Repeat All'),
  one('one', 'Repeat One');

  const VybeRepeatMode(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static VybeRepeatMode fromWire(String? value) {
    return switch (value) {
      'one' => VybeRepeatMode.one,
      'all' => VybeRepeatMode.all,
      _ => VybeRepeatMode.off,
    };
  }
}

class EqBandModel {
  const EqBandModel({
    required this.index,
    required this.centerHz,
    required this.levelMb,
  });

  final int index;
  final int centerHz;
  final int levelMb;

  String get formattedFreq =>
      centerHz >= 1000 ? '${(centerHz / 1000).toStringAsFixed(1)}kHz' : '${centerHz}Hz';
}

class AudioEffectsState {
  const AudioEffectsState({
    this.eqSupported = false,
    this.eqEnabled = false,
    this.minMb = -1500,
    this.maxMb = 1500,
    this.bands = const [],
    this.activePreset = 'Flat',
    this.presets = const [
      'Flat',
      'Deep Bass',
      'Electronic',
      'Vocal Clarity',
      'Treble Spark',
      'Midnight Lounge',
    ],
    this.bassBoostSupported = false,
    this.bassBoostStrength = 0,
    this.normalizationSupported = false,
    this.normalizationEnabled = false,
  });

  final bool eqSupported;
  final bool eqEnabled;
  final int minMb;
  final int maxMb;
  final List<EqBandModel> bands;
  final String activePreset;
  final List<String> presets;
  final bool bassBoostSupported;
  final int bassBoostStrength;
  final bool normalizationSupported;
  final bool normalizationEnabled;

  factory AudioEffectsState.fromMap(Map<Object?, Object?>? map) {
    if (map == null) return const AudioEffectsState();
    final rawBands = map['bands'] as List<Object?>? ?? const [];
    final parsedBands = <EqBandModel>[];
    for (final item in rawBands) {
      if (item is Map<Object?, Object?>) {
        parsedBands.add(
          EqBandModel(
            index: (item['index'] as num?)?.toInt() ?? 0,
            centerHz: (item['centerHz'] as num?)?.toInt() ?? 0,
            levelMb: (item['levelMb'] as num?)?.toInt() ?? 0,
          ),
        );
      }
    }

    final rawPresets = map['presets'] as List<Object?>?;
    final parsedPresets = rawPresets?.whereType<String>().toList() ??
        const AudioEffectsState().presets;

    return AudioEffectsState(
      eqSupported: map['eqSupported'] as bool? ?? false,
      eqEnabled: map['eqEnabled'] as bool? ?? false,
      minMb: (map['minMb'] as num?)?.toInt() ?? -1500,
      maxMb: (map['maxMb'] as num?)?.toInt() ?? 1500,
      bands: parsedBands,
      activePreset: map['activePreset'] as String? ?? 'Flat',
      presets: parsedPresets,
      bassBoostSupported: map['bassBoostSupported'] as bool? ?? false,
      bassBoostStrength: (map['bassBoostStrength'] as num?)?.toInt() ?? 0,
      normalizationSupported: map['normalizationSupported'] as bool? ?? false,
      normalizationEnabled: map['normalizationEnabled'] as bool? ?? false,
    );
  }
}

class PlaybackStateModel {
  const PlaybackStateModel({
    this.isPlaying = false,
    this.currentSongId,
    this.queueSongIds = const [],
    this.queueIndex = 0,
    this.positionMs = 0,
    this.durationMs = 0,
    this.shuffleEnabled = false,
    this.repeatMode = VybeRepeatMode.off,
    this.playbackSpeed = 1.0,
    this.crossfadeSeconds = 0,
    this.sleepTimerRemainingMs = 0,
    this.sleepAfterCurrentTrack = false,
    this.sampleRate = 44100,
    this.channelCount = 2,
    this.eqState = const AudioEffectsState(),
    this.volume = 0.7,
    this.errorMessage,
    this.failedSongId,
  });

  final bool isPlaying;
  final int? currentSongId;
  final List<int> queueSongIds;
  final int queueIndex;
  final int positionMs;
  final int durationMs;
  final bool shuffleEnabled;
  final VybeRepeatMode repeatMode;
  final double playbackSpeed;
  final int crossfadeSeconds;
  final int sleepTimerRemainingMs;
  final bool sleepAfterCurrentTrack;
  final int sampleRate;
  final int channelCount;
  final AudioEffectsState eqState;
  final double volume;
  final String? errorMessage;
  final int? failedSongId;

  bool get hasTrack => currentSongId != null;

  double get progress =>
      durationMs > 0 ? (positionMs / durationMs).clamp(0.0, 1.0) : 0.0;

  PlaybackStateModel copyWith({
    bool? isPlaying,
    int? currentSongId,
    List<int>? queueSongIds,
    int? queueIndex,
    int? positionMs,
    int? durationMs,
    bool? shuffleEnabled,
    VybeRepeatMode? repeatMode,
    double? playbackSpeed,
    int? crossfadeSeconds,
    int? sleepTimerRemainingMs,
    bool? sleepAfterCurrentTrack,
    int? sampleRate,
    int? channelCount,
    AudioEffectsState? eqState,
    double? volume,
    String? errorMessage,
    bool clearError = false,
    int? failedSongId,
  }) {
    return PlaybackStateModel(
      isPlaying: isPlaying ?? this.isPlaying,
      currentSongId: currentSongId ?? this.currentSongId,
      queueSongIds: queueSongIds ?? this.queueSongIds,
      queueIndex: queueIndex ?? this.queueIndex,
      positionMs: positionMs ?? this.positionMs,
      durationMs: durationMs ?? this.durationMs,
      shuffleEnabled: shuffleEnabled ?? this.shuffleEnabled,
      repeatMode: repeatMode ?? this.repeatMode,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      crossfadeSeconds: crossfadeSeconds ?? this.crossfadeSeconds,
      sleepTimerRemainingMs:
          sleepTimerRemainingMs ?? this.sleepTimerRemainingMs,
      sleepAfterCurrentTrack:
          sleepAfterCurrentTrack ?? this.sleepAfterCurrentTrack,
      sampleRate: sampleRate ?? this.sampleRate,
      channelCount: channelCount ?? this.channelCount,
      eqState: eqState ?? this.eqState,
      volume: volume ?? this.volume,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      failedSongId: failedSongId ?? this.failedSongId,
    );
  }
}

Map<String, dynamic> songToNativeMap(SongModel song) {
  return {
    'id': song.id,
    'contentUri': song.contentUri,
    'title': song.title,
    'artist': song.artist,
    'album': song.album,
    'albumId': song.albumId,
    'durationMs': song.durationMs,
  };
}

