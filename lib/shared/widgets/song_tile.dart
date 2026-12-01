import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/core/utils/library_utils.dart';
import 'package:vybe_music/features/library/application/library_controller.dart';
import 'package:vybe_music/features/player/application/playback_controller.dart';
import 'package:vybe_music/features/playlists/presentation/widgets/playlist_dialogs.dart';
import 'package:vybe_music/shared/models/song_model.dart';
import 'package:vybe_music/shared/widgets/artwork_image.dart';

/// Displays an indexed local audio track with artwork, format badge, duration,
/// queue actions, and favourite toggle.
class SongTile extends ConsumerWidget {
  const SongTile({
    super.key,
    required this.song,
    this.queueContext,
    this.queueIndex,
    this.onTap,
    this.trailingExtra,
    this.isActive,
  });

  final SongModel song;
  final List<SongModel>? queueContext;
  final int? queueIndex;
  final VoidCallback? onTap;
  final Widget? trailingExtra;
  final bool? isActive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;
    final activeId = ref.watch(
      playbackControllerProvider.select((s) => s.currentSongId),
    );
    final highlighted = isActive ?? (activeId == song.id);
    final pbController = ref.read(playbackControllerProvider.notifier);

    return RepaintBoundary(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppConstants.radiusSm),
          onTap: onTap ??
              () {
                final list = queueContext ?? [song];
                final startIdx = queueIndex ?? 0;
                pbController.playSongs(list, startIndex: startIdx);
              },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: highlighted
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(AppConstants.radiusSm),
                  color: vybe.accentPrimary.withValues(alpha: 0.12),
                  border: Border.all(
                    color: vybe.accentPrimary.withValues(alpha: 0.4),
                  ),
                )
              : null,
          child: Row(
            children: [
              ArtworkImage(
                songId: song.id,
                albumId: song.albumId,
                size: 50,
                borderRadius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        color: highlighted ? vybe.accentPrimary : null,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: vybe.accentSecondary.withValues(alpha: 0.18),
                          ),
                          child: Text(
                            song.format,
                            style: textTheme.labelSmall?.copyWith(
                              color: vybe.accentPrimary,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${song.artist} • ${song.album}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                formatDuration(song.durationMs),
                style: textTheme.labelMedium,
              ),
              IconButton(
                icon: Icon(
                  song.isFavourite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 20,
                  color: song.isFavourite
                      ? vybe.accentPrimary
                      : VybeColors.textMuted,
                ),
                tooltip: song.isFavourite
                    ? 'Remove from favourites'
                    : 'Add to favourites',
                onPressed: () => ref
                    .read(libraryControllerProvider.notifier)
                    .toggleFavourite(song.id),
              ),
              PopupMenuButton<String>(
                icon: const Icon(
                  Icons.more_vert_rounded,
                  size: 18,
                  color: VybeColors.textMuted,
                ),
                onSelected: (action) {
                  if (action == 'play_next') {
                    pbController.addNext(song);
                  } else if (action == 'add_queue') {
                    pbController.addToQueue(song);
                  } else if (action == 'add_playlist') {
                    showAddToPlaylistSheet(context, song);
                  } else if (action == 'info') {
                    showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(song.title),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Artist: ${song.artist}'),
                            Text('Album: ${song.album}'),
                            Text('Format: ${song.format} (${song.mimeType})'),
                            if (song.bitrate != null && song.bitrate! > 0)
                              Text('Bitrate: ${(song.bitrate! / 1000).round()} kbps'),
                            Text('Duration: ${formatDuration(song.durationMs)}'),
                            Text('Size: ${formatFileSize(song.sizeBytes)}'),
                            Text('Folder: ${song.folderPath}'),
                          ],
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Close'),
                          ),
                        ],
                      ),
                    );
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'play_next',
                    child: Text('Play Next'),
                  ),
                  PopupMenuItem(
                    value: 'add_queue',
                    child: Text('Add to Queue'),
                  ),
                  PopupMenuItem(
                    value: 'add_playlist',
                    child: Text('Add to Playlist'),
                  ),
                  PopupMenuItem(
                    value: 'info',
                    child: Text('Track Info'),
                  ),
                ],
              ),
              ?trailingExtra,
            ],
          ),
        ),
      ),
      ),
    );
  }
}
