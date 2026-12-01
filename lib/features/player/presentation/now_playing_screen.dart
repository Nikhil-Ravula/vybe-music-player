import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/routes/app_routes.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/core/utils/library_utils.dart';
import 'package:vybe_music/features/library/application/library_controller.dart';
import 'package:vybe_music/features/lyrics/presentation/lyrics_sheet.dart';
import 'package:vybe_music/features/player/application/playback_controller.dart';
import 'package:vybe_music/features/player/presentation/widgets/eq_sheet.dart';
import 'package:vybe_music/features/player/presentation/widgets/queue_sheet.dart';
import 'package:vybe_music/features/player/presentation/widgets/sleep_timer_sheet.dart';
import 'package:vybe_music/features/playlists/presentation/widgets/playlist_dialogs.dart';
import 'package:vybe_music/shared/models/playback_models.dart';
import 'package:vybe_music/shared/widgets/artwork_image.dart';
import 'package:vybe_music/shared/widgets/glass_card.dart';
import 'package:vybe_music/shared/widgets/neon_icon_button.dart';
import 'package:vybe_music/shared/widgets/vybe_background.dart';

/// Full Now Playing screen wired to Media3 playback, queue, speed, EQ, and sleep timer.
class NowPlayingScreen extends ConsumerStatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  ConsumerState<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends ConsumerState<NowPlayingScreen> {
  double? _dragSeekMs;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;
    final pb = ref.watch(playbackControllerProvider);
    final song = ref.watch(currentSongProvider);
    final controller = ref.read(playbackControllerProvider.notifier);

    final effectiveDurationMs =
        pb.durationMs > 0 ? pb.durationMs : (song?.durationMs ?? 0);
    final sliderValueMs =
        (_dragSeekMs ?? pb.positionMs.toDouble()).clamp(
      0.0,
      effectiveDurationMs > 0 ? effectiveDurationMs.toDouble() : 1.0,
    );

    final qualityText = song == null
        ? 'OFFLINE AUDIO ENGINE'
        : [
            song.format,
            '${(pb.sampleRate / 1000).toStringAsFixed(1)} kHz',
            if (song.bitrate != null && song.bitrate! > 0)
              '${(song.bitrate! / 1000).round()} kbps',
          ].join(' • ');

    return VybeBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
            onPressed: () => context.pop(),
          ),
          centerTitle: true,
          title: Column(
            children: [
              Text('NOW PLAYING', style: textTheme.labelMedium),
              Text(
                qualityText,
                style: textTheme.labelSmall?.copyWith(color: vybe.accentPrimary),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.blur_on_rounded),
              tooltip: 'Open Visualizer',
              onPressed: () {
                context.pop();
                context.go(AppRoutes.visualizer);
              },
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spaceLg,
              AppConstants.spaceSm,
              AppConstants.spaceLg,
              AppConstants.spaceMd,
            ),
            child: Column(
              children: [
                if (pb.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GlassCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      borderColor: VybeColors.danger,
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: VybeColors.danger,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              pb.errorMessage!,
                              style: textTheme.bodySmall
                                  ?.copyWith(color: VybeColors.danger),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 16),
                            onPressed: controller.clearError,
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints:
                          const BoxConstraints(maxWidth: 320, maxHeight: 320),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: GlassCard(
                          glow: pb.isPlaying,
                          borderRadius: AppConstants.radiusLg,
                          padding: const EdgeInsets.all(14),
                          child: song != null
                              ? ArtworkImage(
                                  songId: song.id,
                                  albumId: song.albumId,
                                  size: 290,
                                  borderRadius: 18,
                                  iconSize: 84,
                                )
                              : DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(18),
                                    gradient: vybe.accentGradient,
                                  ),
                                  child: const Icon(
                                    Icons.music_note_rounded,
                                    size: 88,
                                    color: VybeColors.voidBlack,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppConstants.spaceMd),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song?.title ?? 'No Active Track',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            song != null
                                ? '${song.artist} — ${song.album}'
                                : 'Select a song from your Library to start playback',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    if (song != null)
                      IconButton(
                        icon: Icon(
                          song.isFavourite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: song.isFavourite
                              ? vybe.accentPrimary
                              : VybeColors.textSecondary,
                        ),
                        tooltip: 'Toggle favourite',
                        onPressed: () => ref
                            .read(libraryControllerProvider.notifier)
                            .toggleFavourite(song.id),
                      ),
                  ],
                ),
                const SizedBox(height: AppConstants.spaceSm),
                Slider(
                  value: sliderValueMs,
                  min: 0.0,
                  max: effectiveDurationMs > 0
                      ? effectiveDurationMs.toDouble()
                      : 1.0,
                  onChanged: song == null
                      ? null
                      : (v) => setState(() => _dragSeekMs = v),
                  onChangeEnd: song == null
                      ? null
                      : (v) {
                          setState(() => _dragSeekMs = null);
                          controller.seekTo(v.round());
                        },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        formatDuration(sliderValueMs.round()),
                        style: textTheme.labelMedium,
                      ),
                      Text(
                        formatDuration(effectiveDurationMs),
                        style: textTheme.labelMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppConstants.spaceSm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    NeonIconButton(
                      icon: Icons.shuffle_rounded,
                      active: pb.shuffleEnabled,
                      tooltip: 'Shuffle',
                      onPressed: controller.toggleShuffle,
                    ),
                    NeonIconButton(
                      icon: Icons.skip_previous_rounded,
                      size: 52,
                      iconSize: 28,
                      tooltip: 'Previous',
                      onPressed: controller.skipPrevious,
                    ),
                    NeonIconButton(
                      icon: pb.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      primary: true,
                      size: 68,
                      iconSize: 36,
                      tooltip: pb.isPlaying ? 'Pause' : 'Play',
                      onPressed: controller.togglePlayPause,
                    ),
                    NeonIconButton(
                      icon: Icons.skip_next_rounded,
                      size: 52,
                      iconSize: 28,
                      tooltip: 'Next',
                      onPressed: controller.skipNext,
                    ),
                    NeonIconButton(
                      icon: pb.repeatMode == VybeRepeatMode.one
                          ? Icons.repeat_one_rounded
                          : Icons.repeat_rounded,
                      active: pb.repeatMode != VybeRepeatMode.off,
                      tooltip: pb.repeatMode.label,
                      onPressed: controller.cycleRepeatMode,
                    ),
                  ],
                ),
                const SizedBox(height: AppConstants.spaceMd),
                Row(
                  children: [
                    const Icon(
                      Icons.volume_down_rounded,
                      size: 18,
                      color: VybeColors.textMuted,
                    ),
                    Expanded(
                      child: Slider(
                        value: pb.volume,
                        min: 0.0,
                        max: 1.0,
                        onChanged: controller.setVolume,
                      ),
                    ),
                    const Icon(
                      Icons.volume_up_rounded,
                      size: 18,
                      color: VybeColors.textMuted,
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    PopupMenuButton<double>(
                      tooltip: 'Playback speed',
                      onSelected: controller.setPlaybackSpeed,
                      itemBuilder: (context) => [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
                          .map(
                            (speed) => PopupMenuItem(
                              value: speed,
                              child: Text('${speed}x'),
                            ),
                          )
                          .toList(),
                      child: Chip(
                        avatar: const Icon(Icons.speed_rounded, size: 16),
                        label: Text('${pb.playbackSpeed}x'),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.equalizer_rounded,
                        color: pb.eqState.eqEnabled
                            ? vybe.accentPrimary
                            : VybeColors.textSecondary,
                      ),
                      tooltip: 'Equalizer & Audio DSP',
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        backgroundColor: VybeColors.midnightBase,
                        isScrollControlled: true,
                        showDragHandle: true,
                        builder: (_) => const EqualizerSheet(),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.bedtime_outlined,
                        color: (pb.sleepTimerRemainingMs > 0 ||
                                pb.sleepAfterCurrentTrack)
                            ? vybe.accentPrimary
                            : VybeColors.textSecondary,
                      ),
                      tooltip: 'Sleep Timer',
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        backgroundColor: VybeColors.midnightBase,
                        showDragHandle: true,
                        builder: (_) => const SleepTimerSheet(),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.lyrics_outlined),
                      tooltip: 'Synchronized Lyrics',
                      onPressed: song == null
                          ? null
                          : () => showModalBottomSheet<void>(
                                context: context,
                                backgroundColor: VybeColors.midnightBase,
                                isScrollControlled: true,
                                showDragHandle: true,
                                builder: (_) => LyricsSheet(song: song),
                              ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.playlist_add_rounded),
                      tooltip: 'Add to Playlist',
                      onPressed: song == null
                          ? null
                          : () => showAddToPlaylistSheet(context, song),
                    ),
                    IconButton(
                      icon: const Icon(Icons.queue_music_rounded),
                      tooltip: 'Playback Queue',
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        backgroundColor: VybeColors.midnightBase,
                        isScrollControlled: true,
                        showDragHandle: true,
                        builder: (_) => const QueueSheet(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
