import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/core/utils/library_utils.dart';
import 'package:vybe_music/features/player/application/playback_controller.dart';
import 'package:vybe_music/shared/widgets/artwork_image.dart';

/// Interactive active playback queue with tap-to-jump, drag-to-reorder, and remove.
class QueueSheet extends ConsumerWidget {
  const QueueSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(queueSongsProvider);
    final pb = ref.watch(playbackControllerProvider);
    final controller = ref.read(playbackControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.68,
      maxChildSize: 0.92,
      builder: (context, scrollController) {
        return SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppConstants.spaceMd,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Up Next (${queue.length})',
                      style: textTheme.headlineSmall,
                    ),
                    Text(
                      pb.shuffleEnabled ? 'Shuffle On' : 'In Order',
                      style: textTheme.labelMedium?.copyWith(
                        color: vybe.accentPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: queue.isEmpty
                    ? Center(
                        child: Text(
                          'Queue is empty.',
                          style: textTheme.bodyMedium,
                        ),
                      )
                    : ReorderableListView.builder(
                        scrollController: scrollController,
                        padding: const EdgeInsets.only(bottom: 20),
                        itemCount: queue.length,
                      onReorderItem: controller.reorderQueue,
                      itemBuilder: (context, index) {
                        final song = queue[index];
                        final active = index == pb.queueIndex;
                        return ListTile(
                          key: ValueKey('q_${song.id}_$index'),
                          leading: ArtworkImage(
                            songId: song.id,
                            albumId: song.albumId,
                            size: 44,
                            borderRadius: 10,
                          ),
                          title: Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium?.copyWith(
                              color: active ? vybe.accentPrimary : null,
                            ),
                          ),
                          subtitle: Text(
                            '${song.artist} • ${formatDuration(song.durationMs)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                tooltip: 'Remove from queue',
                                onPressed: () =>
                                    controller.removeFromQueue(index),
                              ),
                              ReorderableDragStartListener(
                                index: index,
                                child: const Icon(Icons.drag_handle_rounded),
                              ),
                            ],
                          ),
                          onTap: () => controller.skipToQueueIndex(index),
                        );
                      },
                    ),
              ),
            ],
          ),
        );
      },
    );
  }
}
