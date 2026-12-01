import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/core/utils/library_utils.dart';
import 'package:vybe_music/features/library/application/library_controller.dart';
import 'package:vybe_music/features/player/application/playback_controller.dart';
import 'package:vybe_music/features/playlists/presentation/playlists_screen.dart';
import 'package:vybe_music/services/music_scanner_service.dart';
import 'package:vybe_music/shared/models/song_model.dart';
import 'package:vybe_music/shared/widgets/artwork_image.dart';
import 'package:vybe_music/shared/widgets/glass_card.dart';
import 'package:vybe_music/shared/widgets/song_tile.dart';

/// Music Library screen with 6 sections: Songs, Albums, Artists, Folders, Playlists, Favourites.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final _searchController = TextEditingController();

  static const _sections = [
    'Songs',
    'Albums',
    'Artists',
    'Folders',
    'Playlists',
    'Favourites',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(libraryControllerProvider);
    final controller = ref.read(libraryControllerProvider.notifier);
    final songs = ref.watch(filteredSongsProvider);
    final formats = ref.watch(availableFormatsProvider);
    final duplicates = ref.watch(duplicateGroupsProvider);
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;

    return DefaultTabController(
      length: _sections.length,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text('Music Library', style: textTheme.headlineSmall),
          actions: [
            if (duplicates.isNotEmpty)
              IconButton(
                icon: Badge(
                  label: Text('${duplicates.length}'),
                  child: const Icon(Icons.copy_all_rounded),
                ),
                tooltip: 'Duplicate tracks detected',
                onPressed: () => _showDuplicatesSheet(context, duplicates),
              ),
            PopupMenuButton<LibrarySortField>(
              icon: const Icon(Icons.sort_rounded),
              tooltip: 'Sort songs',
              onSelected: (field) => controller.setSort(field),
              itemBuilder: (context) => LibrarySortField.values.map((field) {
                final selected = filter.sortField == field;
                return PopupMenuItem(
                  value: field,
                  child: Row(
                    children: [
                      Expanded(child: Text(field.label)),
                      if (selected)
                        Icon(
                          filter.sortAscending
                              ? Icons.arrow_upward_rounded
                              : Icons.arrow_downward_rounded,
                          size: 16,
                          color: vybe.accentPrimary,
                        ),
                    ],
                  ),
                );
              }).toList(),
            ),
            IconButton(
              icon: filter.isScanning
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: vybe.accentPrimary,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded),
              tooltip: 'Rescan local music',
              onPressed: filter.isScanning ? null : controller.rescanLibrary,
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: vybe.accentPrimary,
            labelColor: vybe.accentPrimary,
            unselectedLabelColor: textTheme.bodyMedium?.color,
            dividerColor: Colors.white.withValues(alpha: 0.08),
            tabs: _sections.map((s) => Tab(text: s)).toList(),
          ),
        ),
        body: Column(
          children: [
            if (filter.permissionStatus != AudioPermissionStatus.granted)
              _PermissionBanner(
                status: filter.permissionStatus,
                onGrant: controller.requestPermissionAndScan,
                onOpenSettings: controller.openAppSettings,
              ),
            if (filter.errorMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppConstants.spaceMd,
                  AppConstants.spaceSm,
                  AppConstants.spaceMd,
                  0,
                ),
                child: GlassCard(
                  borderColor: VybeColors.danger.withValues(alpha: 0.6),
                  child: Text(
                    filter.errorMessage!,
                    style: textTheme.bodyMedium
                        ?.copyWith(color: VybeColors.danger),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spaceMd,
                AppConstants.spaceSm,
                AppConstants.spaceMd,
                AppConstants.spaceXs,
              ),
              child: TextField(
                controller: _searchController,
                onChanged: controller.setSearchQuery,
                decoration: InputDecoration(
                  hintText: 'Search title, artist, album, or folder...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: filter.searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            controller.setSearchQuery('');
                          },
                        )
                      : null,
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.06),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                    borderSide: BorderSide(color: vybe.glassBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                    borderSide: BorderSide(color: vybe.glassBorder),
                  ),
                ),
              ),
            ),
            if (formats.isNotEmpty)
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppConstants.spaceMd,
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('All (${songs.length})'),
                        selected: filter.formatFilter == null,
                        onSelected: (_) => controller.setFormatFilter(null),
                      ),
                    ),
                    ...formats.map(
                      (fmt) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(fmt),
                          selected: filter.formatFilter == fmt,
                          onSelected: (_) => controller.setFormatFilter(fmt),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: TabBarView(
                children: [
                  _SongsTab(songs: songs, isScanning: filter.isScanning),
                  const _AlbumsTab(),
                  const _ArtistsTab(),
                  const _FoldersTab(),
                  const _LibraryPlaylistsTab(),
                  const _FavouritesTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDuplicatesSheet(
    BuildContext context,
    List<DuplicateGroup> duplicates,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: VybeColors.midnightBase,
      showDragHandle: true,
      builder: (context) {
        final textTheme = Theme.of(context).textTheme;
        return SafeArea(
          top: false,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spaceMd,
              AppConstants.spaceMd,
              AppConstants.spaceMd,
              28,
            ),
            itemCount: duplicates.length,
          separatorBuilder: (context, index) =>
              const SizedBox(height: AppConstants.spaceMd),
          itemBuilder: (context, index) {
            final group = duplicates[index];
            return GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Potential Duplicate (${group.songs.length} files)',
                    style: textTheme.titleMedium,
                  ),
                  Text(group.reason, style: textTheme.bodySmall),
                  const SizedBox(height: 8),
                  ...group.songs.map(
                    (s) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        '• ${s.title} (${s.format}, ${formatFileSize(s.sizeBytes)}) — ${s.folderPath}',
                        style: textTheme.bodyMedium,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
          ),
        );
      },
    );
  }
}

class _PermissionBanner extends StatelessWidget {
  const _PermissionBanner({
    required this.status,
    required this.onGrant,
    required this.onOpenSettings,
  });

  final AudioPermissionStatus status;
  final VoidCallback onGrant;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;
    final permanent = status == AudioPermissionStatus.permanentlyDenied;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spaceMd,
        AppConstants.spaceSm,
        AppConstants.spaceMd,
        0,
      ),
      child: GlassCard(
        glow: true,
        child: Row(
          children: [
            Icon(Icons.audio_file_rounded, color: vybe.accentPrimary, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Local Audio Access', style: textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    permanent
                        ? 'Permission denied permanently. Enable Music & audio in Android Settings.'
                        : 'Grant read-only audio permission to index songs stored on your device.',
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: permanent ? onOpenSettings : onGrant,
              child: Text(permanent ? 'Settings' : 'Allow'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SongsTab extends StatelessWidget {
  const _SongsTab({required this.songs, required this.isScanning});

  final List<SongModel> songs;
  final bool isScanning;

  @override
  Widget build(BuildContext context) {
    if (songs.isEmpty) {
      return _EmptyLibraryView(
        title: isScanning ? 'Scanning local storage...' : 'No Music Found',
        subtitle: isScanning
            ? 'Reading MediaStore audio metadata'
            : 'Add audio files to your phone or tap Rescan in the top right.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spaceSm,
        AppConstants.spaceSm,
        AppConstants.spaceSm,
        170,
      ),
      itemExtent: 68.0,
      itemCount: songs.length,
      itemBuilder: (context, index) => SongTile(
        song: songs[index],
        queueContext: songs,
        queueIndex: index,
      ),
    );
  }
}

class _AlbumsTab extends ConsumerWidget {
  const _AlbumsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final albums = ref.watch(albumGroupsProvider);
    if (albums.isEmpty) {
      return const _EmptyLibraryView(
        title: 'No Albums Yet',
        subtitle: 'Albums will appear here once local tracks are indexed.',
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spaceMd,
        AppConstants.spaceSm,
        AppConstants.spaceMd,
        170,
      ),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.82,
      ),
      itemCount: albums.length,
      itemBuilder: (context, index) {
        final album = albums[index];
        return GlassCard(
          padding: const EdgeInsets.all(10),
          onTap: () => _showGroupTracks(
            context,
            title: album.name,
            subtitle: '${album.artist} • ${album.songCount} tracks',
            songs: album.songs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: ArtworkImage(
                      songId: album.songs.first.id,
                      albumId: album.albumId,
                      size: 160,
                      borderRadius: 14,
                      iconSize: 40,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                album.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                '${album.artist} • ${album.songCount}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ArtistsTab extends ConsumerWidget {
  const _ArtistsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final artists = ref.watch(artistGroupsProvider);
    if (artists.isEmpty) {
      return const _EmptyLibraryView(
        title: 'No Artists Yet',
        subtitle: 'Artists will appear here once local tracks are indexed.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spaceMd,
        AppConstants.spaceSm,
        AppConstants.spaceMd,
        170,
      ),
      itemCount: artists.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final artist = artists[index];
        return GlassCard(
          onTap: () => _showGroupTracks(
            context,
            title: artist.name,
            subtitle:
                '${artist.albumCount} albums • ${artist.songs.length} tracks',
            songs: artist.songs,
          ),
          child: Row(
            children: [
              ArtworkImage(
                songId: artist.songs.first.id,
                albumId: artist.songs.first.albumId,
                size: 48,
                borderRadius: 24,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      artist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${artist.albumCount} albums • ${artist.songs.length} songs',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        );
      },
    );
  }
}

class _FoldersTab extends ConsumerWidget {
  const _FoldersTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folders = ref.watch(folderGroupsProvider);
    final vybe = context.vybe;
    if (folders.isEmpty) {
      return const _EmptyLibraryView(
        title: 'No Folders Found',
        subtitle: 'Audio folders from shared storage will appear here.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spaceMd,
        AppConstants.spaceSm,
        AppConstants.spaceMd,
        170,
      ),
      itemCount: folders.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final folder = folders[index];
        return GlassCard(
          onTap: () => _showGroupTracks(
            context,
            title: folder.name,
            subtitle: folder.path,
            songs: folder.songs,
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: vybe.accentPrimary.withValues(alpha: 0.14),
                ),
                child: Icon(Icons.folder_rounded, color: vybe.accentPrimary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      folder.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${folder.path} • ${folder.songs.length} tracks',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        );
      },
    );
  }
}

class _LibraryPlaylistsTab extends ConsumerWidget {
  const _LibraryPlaylistsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlistsAsync = ref.watch(playlistsStreamProvider);
    final playlists = playlistsAsync.asData?.value ?? const [];

    if (playlists.isEmpty) {
      return const _EmptyLibraryView(
        title: 'No Playlists Created',
        subtitle: 'Create custom playlists from the Playlists tab.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spaceMd,
        AppConstants.spaceSm,
        AppConstants.spaceMd,
        170,
      ),
      itemCount: playlists.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final pl = playlists[index];
        return GlassCard(
          onTap: () => showPlaylistDetailSheet(context, pl),
          child: Row(
            children: [
              Icon(Icons.queue_music_rounded, color: context.vybe.accentPrimary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(pl.name, style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      '${pl.trackCount} tracks',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        );
      },
    );
  }
}

class _FavouritesTab extends ConsumerWidget {
  const _FavouritesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favs = ref.watch(favouriteSongsStreamProvider).asData?.value ?? const [];
    if (favs.isEmpty) {
      return const _EmptyLibraryView(
        title: 'No Favourites Yet',
        subtitle: 'Tap the heart icon on any track to save it locally.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spaceSm,
        AppConstants.spaceSm,
        AppConstants.spaceSm,
        170,
      ),
      itemExtent: 68.0,
      itemCount: favs.length,
      itemBuilder: (context, index) => SongTile(
        song: favs[index],
        queueContext: favs,
        queueIndex: index,
      ),
    );
  }
}

class _EmptyLibraryView extends StatelessWidget {
  const _EmptyLibraryView({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 150),
        child: GlassCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.library_music_outlined,
                size: 42,
                color: context.vybe.accentPrimary,
              ),
              const SizedBox(height: 10),
              Text(title, style: textTheme.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 6),
              Text(subtitle, style: textTheme.bodySmall, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}

void _showGroupTracks(
  BuildContext context, {
  required String title,
  required String subtitle,
  required List<SongModel> songs,
}) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: VybeColors.midnightBase,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (context, scrollController) {
          return SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Consumer(
                      builder: (ctx, ref, _) => FilledButton.icon(
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: const Text('Play All'),
                        onPressed: songs.isEmpty
                            ? null
                            : () {
                                ref
                                    .read(playbackControllerProvider.notifier)
                                    .playSongs(songs, startIndex: 0);
                                Navigator.pop(context);
                              },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  padding: const EdgeInsets.only(bottom: 24),
                  itemExtent: 68.0,
                  itemCount: songs.length,
                  itemBuilder: (context, index) => SongTile(
                    song: songs[index],
                    queueContext: songs,
                    queueIndex: index,
                  ),
                ),
              ),
            ],
            ),
          );
        },
      );
    },
  );
}
