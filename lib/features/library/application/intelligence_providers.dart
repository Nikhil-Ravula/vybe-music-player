import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vybe_music/core/theme/theme_controller.dart';
import 'package:vybe_music/features/library/application/library_controller.dart';
import 'package:vybe_music/services/mood_analyzer_service.dart';
import 'package:vybe_music/shared/models/song_model.dart';

abstract final class _IntelPrefKeys {
  static const enabled = 'vybe_intelligent_features_enabled';
}

class IntelligentFeaturesNotifier extends Notifier<bool> {
  @override
  bool build() {
    return ref.watch(sharedPreferencesProvider).getBool(_IntelPrefKeys.enabled) ??
        true;
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    await ref
        .read(sharedPreferencesProvider)
        .setBool(_IntelPrefKeys.enabled, value);
  }
}

final intelligentFeaturesEnabledProvider =
    NotifierProvider<IntelligentFeaturesNotifier, bool>(
  IntelligentFeaturesNotifier.new,
);

final smartPlaylistsProvider = Provider<List<SmartPlaylistModel>>((ref) {
  if (!ref.watch(intelligentFeaturesEnabledProvider)) return const [];
  final songs =
      ref.watch(availableSongsStreamProvider).asData?.value ?? const [];
  return MoodAnalyzerService.buildSmartPlaylists(songs);
});

final recommendedSongsProvider = Provider<List<SongModel>>((ref) {
  if (!ref.watch(intelligentFeaturesEnabledProvider)) return const [];
  final songs =
      ref.watch(availableSongsStreamProvider).asData?.value ?? const [];
  final recent =
      ref.watch(recentlyPlayedStreamProvider).asData?.value ?? const [];
  return MoodAnalyzerService.buildRecommendations(
    allSongs: songs,
    recentlyPlayed: recent,
  );
});

final listeningStatsProvider = Provider<ListeningStatsSummary>((ref) {
  final songs =
      ref.watch(availableSongsStreamProvider).asData?.value ?? const [];
  return MoodAnalyzerService.computeStats(songs);
});

