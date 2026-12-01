import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/core/utils/library_utils.dart';
import 'package:vybe_music/data/database/database_provider.dart';
import 'package:vybe_music/features/library/application/intelligence_providers.dart';
import 'package:vybe_music/features/library/application/library_controller.dart';
import 'package:vybe_music/features/player/application/playback_controller.dart';
import 'package:vybe_music/features/playlists/presentation/widgets/playlist_dialogs.dart';
import 'package:vybe_music/shared/models/song_model.dart';
import 'package:vybe_music/shared/widgets/artwork_image.dart';
import 'package:vybe_music/shared/widgets/glass_card.dart';

final playlistTracksStreamProvider =
    StreamProvider.family<List<({int entryId, SongModel song})>, int>(
  (ref, playlistId) {
    return ref.watch(appDatabaseProvider).watchPlaylistSongs(playlistId);
  },
);

/// Full local playlist CRUD, drag-to-reorder, add/remove tracks, and Play All screen.
class PlaylistsScreen extends ConsumerWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;
    final playlistsAsync = ref.watch(playlistsStreamProvider);
    final playlists = playlistsAsync.asData?.value ?? const [];
    final smartPlaylists = ref.watch(smartPlaylistsProvider);
    final db = ref.read(appDatabaseProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text('Playlists', style: textTheme.headlineSmall),
        actions: [
          IconButton(
            icon: const Icon(Icons.playlist_add_rounded),
            tooltip: 'Create playlist',
            onPressed: () async {
              final name = await showPlaylistNameDialog(
                context,
                title: 'New Playlist',
                confirmLabel: 'Create',
              );
              if (name != null) {
                await db.createPlaylist(name);
              }
            },
          ),
        ],
      ),
      body: playlists.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 150),
                child: GlassCard(
                  glow: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.queue_music_rounded,
                        size: 46,
                        color: vybe.accentPrimary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No Local Playlists Yet',
                        style: textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Create offline playlists stored locally in SQLite and '
                        'reorder your tracks freely.',
                        style: textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Create Playlist'),
                        onPressed: () async {
                          final name = await showPlaylistNameDialog(
                            context,
                            title: 'New Playlist',
                            confirmLabel: 'Create',
                          );
                          if (name != null) {
                            await db.createPlaylist(name);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spaceMd,
                AppConstants.spaceSm,
                AppConstants.spaceMd,
                170,
              ),
              children: [
                if (smartPlaylists.isNotEmpty) ...[
                  Text('SMART PLAYLISTS (OFFLINE)', style: textTheme.labelMedium),
                  const SizedBox(height: 8),
                  ...smartPlaylists.map(
                    (sp) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: GlassCard(
                        onTap: () => ref
                            .read(playbackControllerProvider.notifier)
                            .playSongs(sp.songs, startIndex: 0),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                color: vybe.accentPrimary.withValues(alpha: 0.14),
                              ),
                              child: Icon(
                                Icons.auto_awesome_rounded,
                                color: vybe.accentPrimary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(sp.title, style: textTheme.titleMedium),
                                  Text(
                                    '${sp.subtitle} • ${sp.songs.length} tracks',
                                    style: textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.play_arrow_rounded),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppConstants.spaceMd),
                ],
                Text('YOUR PLAYLISTS', style: textTheme.labelMedium),
                const SizedBox(height: 8),
                ...List.generate(playlists.length, (index) {
                  final pl = playlists[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GlassCard(
                      onTap: () => showPlaylistDetailSheet(context, pl),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              gradient: LinearGradient(
                                colors: [
                                  vybe.accentPrimary.withValues(alpha: 0.35),
                                  vybe.accentSecondary.withValues(alpha: 0.25),
                                ],
                              ),
                            ),
                            child: Icon(
                              Icons.queue_music_rounded,
                              color: vybe.accentPrimary,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  pl.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.titleMedium,
                                ),
                                Text(
                                  '${pl.trackCount} tracks',
                                  style: textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (action) async {
                              if (action == 'rename') {
                                final newName = await showPlaylistNameDialog(
                                  context,
                                  title: 'Rename Playlist',
                                  confirmLabel: 'Save',
                                  initialValue: pl.name,
                                );
                                if (newName != null) {
                                  await db.renamePlaylist(pl.id, newName);
                                }
                              } else if (action == 'delete') {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Text('Delete "${pl.name}"?'),
                                    content: const Text(
                                      'Your audio files will remain untouched on device storage.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: const Text('Cancel'),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text('Delete'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  await db.deletePlaylist(pl.id);
                                }
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'rename',
                                child: Text('Rename'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
    );
  }
}

/// Interactive playlist detail bottom sheet with Play All, Add Songs, Remove, and Drag Reorder.
Future<void> showPlaylistDetailSheet(
  BuildContext context,
  PlaylistSummary playlist,
) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: VybeColors.midnightBase,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PlaylistDetailSheet(playlist: playlist),
  );
}

class _PlaylistDetailSheet extends ConsumerWidget {
  const _PlaylistDetailSheet({required this.playlist});

  final PlaylistSummary playlist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries =
        ref.watch(playlistTracksStreamProvider(playlist.id)).asData?.value ??
            const [];
    final songs = entries.map((e) => e.song).toList();
    final db = ref.read(appDatabaseProvider);
    final pbCtrl = ref.read(playbackControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      maxChildSize: 0.94,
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
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(playlist.name, style: textTheme.headlineSmall),
                        Text(
                          '${songs.length} tracks',
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline_rounded),
                    tooltip: 'Add songs',
                    onPressed: () =>
                        _showAddSongsPicker(context, ref, playlist.id),
                  ),
                  FilledButton.icon(
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Play All'),
                    onPressed: songs.isEmpty
                        ? null
                        : () {
                            pbCtrl.playSongs(songs, startIndex: 0);
                            Navigator.pop(context);
                          },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add Local Songs'),
                        onPressed: () =>
                            _showAddSongsPicker(context, ref, playlist.id),
                      ),
                    )
                  : ReorderableListView.builder(
                      scrollController: scrollController,
                      padding: const EdgeInsets.only(bottom: 20),
                      itemCount: entries.length,
                      onReorderItem: (oldIndex, newIndex) async {
                        final ids = entries.map((e) => e.entryId).toList();
                        final moved = ids.removeAt(oldIndex);
                        ids.insert(newIndex, moved);
                        await db.reorderPlaylistTracks(playlist.id, ids);
                      },
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        final song = entry.song;
                        return ListTile(
                          key: ValueKey('pl_${entry.entryId}'),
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
                            style: textTheme.titleMedium,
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
                                icon: Icon(
                                  Icons.remove_circle_outline_rounded,
                                  size: 19,
                                  color: vybe.accentSecondary,
                                ),
                                tooltip: 'Remove from playlist',
                                onPressed: () => db.removeTrackFromPlaylist(
                                  playlist.id,
                                  entry.entryId,
                                ),
                              ),
                              ReorderableDragStartListener(
                                index: index,
                                child: const Icon(Icons.drag_handle_rounded),
                              ),
                            ],
                          ),
                          onTap: () => pbCtrl.playSongs(songs, startIndex: index),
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

  Future<void> _showAddSongsPicker(
    BuildContext context,
    WidgetRef ref,
    int playlistId,
  ) {
    final allSongs =
        ref.read(availableSongsStreamProvider).asData?.value ?? const [];
    final db = ref.read(appDatabaseProvider);
    var query = '';

    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: VybeColors.midnightBase,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final filtered = allSongs.where((s) {
              if (query.isEmpty) return true;
              final q = query.toLowerCase();
              return s.title.toLowerCase().contains(q) ||
                  s.artist.toLowerCase().contains(q);
            }).toList();

            return SafeArea(
              top: false,
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.72,
                child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppConstants.spaceMd,
                    ),
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Filter songs to add...',
                        prefixIcon: Icon(Icons.search_rounded),
                        isDense: true,
                      ),
                      onChanged: (v) => setModalState(() => query = v),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.only(bottom: 20),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, index) {
                        final song = filtered[index];
                        return ListTile(
                          leading: ArtworkImage(
                            songId: song.id,
                            albumId: song.albumId,
                            size: 40,
                            borderRadius: 8,
                          ),
                          title: Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.add_rounded),
                          onTap: () async {
                            await db.addSongToPlaylist(playlistId, song.id);
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text('Added "${song.title}"'),
                                  duration: const Duration(milliseconds: 900),
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
                  ),
                ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
