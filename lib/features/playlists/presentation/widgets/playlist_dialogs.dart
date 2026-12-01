import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/data/database/database_provider.dart';
import 'package:vybe_music/features/library/application/library_controller.dart';
import 'package:vybe_music/shared/models/song_model.dart';

/// Quick modal sheet to add any track to an existing or newly created playlist.
Future<void> showAddToPlaylistSheet(BuildContext context, SongModel song) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: VybeColors.midnightBase,
    showDragHandle: true,
    builder: (_) => _AddToPlaylistSheet(song: song),
  );
}

class _AddToPlaylistSheet extends ConsumerWidget {
  const _AddToPlaylistSheet({required this.song});

  final SongModel song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(playlistsStreamProvider).asData?.value ?? const [];
    final db = ref.read(appDatabaseProvider);
    final vybe = context.vybe;
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppConstants.spaceMd,
          0,
          AppConstants.spaceMd,
          AppConstants.spaceLg,
        ),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Add to Playlist', style: textTheme.headlineSmall),
          Text(
            song.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: AppConstants.spaceMd),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: vybe.accentPrimary.withValues(alpha: 0.16),
              child: Icon(Icons.add_rounded, color: vybe.accentPrimary),
            ),
            title: const Text('Create New Playlist'),
            onTap: () async {
              final name = await showPlaylistNameDialog(
                context,
                title: 'New Playlist',
                confirmLabel: 'Create & Add',
              );
              if (name != null) {
                final pid = await db.createPlaylist(name);
                await db.addSongToPlaylist(pid, song.id);
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Added to "$name"')),
                  );
                }
              }
            },
          ),
          const Divider(height: 12),
          if (playlists.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No playlists yet. Create one above!',
                style: textTheme.bodyMedium,
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: playlists.length,
                itemBuilder: (context, index) {
                  final pl = playlists[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.queue_music_rounded,
                      color: vybe.accentPrimary,
                    ),
                    title: Text(pl.name),
                    subtitle: Text('${pl.trackCount} tracks'),
                    onTap: () async {
                      await db.addSongToPlaylist(pl.id, song.id);
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Added to "${pl.name}"')),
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
  }
}

/// Reusable dialog to create or rename a playlist with input validation.
Future<String?> showPlaylistNameDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String initialValue = '',
}) {
  final controller = TextEditingController(text: initialValue);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 80,
        decoration: const InputDecoration(
          hintText: 'Enter playlist name...',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = controller.text.trim();
            if (name.isNotEmpty) {
              Navigator.pop(ctx, name);
            }
          },
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
}

