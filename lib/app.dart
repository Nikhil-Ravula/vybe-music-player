import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/routes/app_router.dart';
import 'package:vybe_music/core/theme/artwork_theme_extractor.dart';
import 'package:vybe_music/core/theme/theme_controller.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/features/player/application/playback_controller.dart';
import 'package:vybe_music/services/music_scanner_service.dart';
import 'package:vybe_music/shared/models/song_model.dart';

/// Root VYBE application widget wiring Riverpod theme config, dynamic
/// offline artwork theming, and GoRouter.
class VybeApp extends ConsumerWidget {
  const VybeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeConfig = ref.watch(themeControllerProvider);
    final router = ref.watch(appRouterProvider);

    ref.listen<SongModel?>(currentSongProvider, (prev, next) {
      _syncDynamicTheme(ref, next, themeConfig.dynamicArtworkTheme);
    });

    ref.listen<bool>(
      themeControllerProvider.select((c) => c.dynamicArtworkTheme),
      (prev, enabled) {
        final song = ref.read(currentSongProvider);
        _syncDynamicTheme(ref, song, enabled);
      },
    );

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: buildVybeTheme(themeConfig),
      routerConfig: router,
    );
  }

  Future<void> _syncDynamicTheme(
    WidgetRef ref,
    SongModel? song,
    bool enabled,
  ) async {
    final themeCtrl = ref.read(themeControllerProvider.notifier);
    if (!enabled || song == null) {
      themeCtrl.setDynamicArtworkColors(primary: null, secondary: null);
      return;
    }

    final bytes = await ref
        .read(musicScannerServiceProvider)
        .getAlbumArt(song.id, song.albumId);
    if (bytes == null || bytes.isEmpty) {
      themeCtrl.setDynamicArtworkColors(primary: null, secondary: null);
      return;
    }

    final extracted = await extractArtworkAccentColors(bytes);
    if (ref.read(currentSongProvider)?.id != song.id) return;
    if (extracted != null) {
      themeCtrl.setDynamicArtworkColors(
        primary: extracted.primary,
        secondary: extracted.secondary,
      );
    } else {
      themeCtrl.setDynamicArtworkColors(primary: null, secondary: null);
    }
  }
}
