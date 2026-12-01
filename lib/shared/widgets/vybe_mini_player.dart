import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/routes/app_routes.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/features/player/application/playback_controller.dart';
import 'package:vybe_music/shared/widgets/artwork_image.dart';
import 'package:vybe_music/shared/widgets/glass_card.dart';
import 'package:vybe_music/shared/widgets/neon_icon_button.dart';

/// Persistent mini-player bar bound to live Media3 playback state.
class VybeMiniPlayer extends ConsumerWidget {
  const VybeMiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vybe = context.vybe;
    final textTheme = Theme.of(context).textTheme;
    final pb = ref.watch(playbackControllerProvider);
    final song = ref.watch(currentSongProvider);
    final controller = ref.read(playbackControllerProvider.notifier);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spaceMd,
        0,
        AppConstants.spaceMd,
        AppConstants.spaceSm,
      ),
      child: GlassCard(
        padding: EdgeInsets.zero,
        borderRadius: AppConstants.radiusMd,
        glow: pb.isPlaying,
        onTap: () => context.push(AppRoutes.nowPlaying),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  if (song != null)
                    ArtworkImage(
                      songId: song.id,
                      albumId: song.albumId,
                      size: 44,
                      borderRadius: 12,
                    )
                  else
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: vybe.accentGradient,
                      ),
                      child: const Icon(
                        Icons.graphic_eq_rounded,
                        color: VybeColors.voidBlack,
                        size: 24,
                      ),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          song?.title ?? 'Ready for Local Audio',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          song != null
                              ? '${song.artist} • ${song.format}'
                              : 'Tap any song in Library to play',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (song != null)
                    IconButton(
                      icon: const Icon(Icons.skip_next_rounded),
                      tooltip: 'Next track',
                      onPressed: controller.skipNext,
                    )
                  else
                    NeonIconButton(
                      icon: Icons.auto_awesome_rounded,
                      tooltip: 'Open Visualizer',
                      size: 38,
                      iconSize: 19,
                      onPressed: () => context.go(AppRoutes.visualizer),
                    ),
                  const SizedBox(width: 4),
                  NeonIconButton(
                    icon: pb.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    tooltip: pb.isPlaying ? 'Pause' : 'Play',
                    primary: true,
                    size: 40,
                    iconSize: 22,
                    onPressed: song != null
                        ? controller.togglePlayPause
                        : () => context.push(AppRoutes.nowPlaying),
                  ),
                ],
              ),
            ),
            if (song != null)
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(AppConstants.radiusMd),
                ),
                child: LinearProgressIndicator(
                  value: pb.progress,
                  minHeight: 2.5,
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  valueColor: AlwaysStoppedAnimation<Color>(vybe.accentPrimary),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
