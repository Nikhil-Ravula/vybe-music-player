import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/routes/app_routes.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/core/utils/library_utils.dart';
import 'package:vybe_music/features/library/application/intelligence_providers.dart';
import 'package:vybe_music/features/library/application/library_controller.dart';
import 'package:vybe_music/features/player/application/playback_controller.dart';
import 'package:vybe_music/features/playlists/presentation/playlists_screen.dart';
import 'package:vybe_music/services/mood_analyzer_service.dart';
import 'package:vybe_music/services/music_scanner_service.dart';
import 'package:vybe_music/shared/models/song_model.dart';
import 'package:vybe_music/shared/widgets/artwork_image.dart';
import 'package:vybe_music/shared/widgets/glass_card.dart';
import 'package:vybe_music/shared/widgets/song_tile.dart';

/// Home Dashboard surfacing live local library insights from Drift & MediaStore.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;
    final libState = ref.watch(libraryControllerProvider);
    final allSongs =
        ref.watch(availableSongsStreamProvider).asData?.value ?? const [];
    final recentlyAdded = ref.watch(recentlyAddedSongsProvider);
    final recentlyPlayed =
        ref.watch(recentlyPlayedStreamProvider).asData?.value ?? const [];
    final favourites =
        ref.watch(favouriteSongsStreamProvider).asData?.value ?? const [];
    final mostPlayed =
        ref.watch(mostPlayedStreamProvider).asData?.value ?? const [];
    final playlists =
        ref.watch(playlistsStreamProvider).asData?.value ?? const [];
    final smartPlaylists = ref.watch(smartPlaylistsProvider);
    final recommendations = ref.watch(recommendedSongsProvider);
    final stats = ref.watch(listeningStatsProvider);
    final allAlbums = ref.watch(albumGroupsProvider);
    final recentAlbumKeys = recentlyPlayed
        .map((s) => '${s.album}::${s.albumId ?? s.artist}')
        .toSet();
    final recentAlbums = allAlbums
        .where((a) => recentAlbumKeys.contains('${a.name}::${a.albumId ?? a.artist}'))
        .toList();

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          floating: true,
          title: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  'assets/images/vybe_logo.png',
                  width: 30,
                  height: 30,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 10),
              ShaderMask(
                shaderCallback: (bounds) =>
                    vybe.accentGradient.createShader(bounds),
                child: Text(
                  AppConstants.appName,
                  style: textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                    letterSpacing: 2.2,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppConstants.radiusPill),
                  color: vybe.accentPrimary.withValues(alpha: 0.14),
                  border: Border.all(
                    color: vybe.accentPrimary.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  'OFFLINE',
                  style: textTheme.labelSmall?.copyWith(
                    color: vybe.accentPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.search_rounded),
              tooltip: 'Search library',
              onPressed: () => context.go(AppRoutes.library),
            ),
          ],
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppConstants.spaceMd,
            AppConstants.spaceSm,
            AppConstants.spaceMd,
            170,
          ),
          sliver: SliverList.list(
            children: [
              GlassCard(
                glow: true,
                onTap: libState.permissionStatus !=
                        AudioPermissionStatus.granted
                    ? () => ref
                        .read(libraryControllerProvider.notifier)
                        .requestPermissionAndScan()
                    : () => context.go(AppRoutes.library),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: vybe.accentGradient,
                      ),
                      child: const Icon(
                        Icons.graphic_eq_rounded,
                        color: Colors.black,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            libState.permissionStatus ==
                                    AudioPermissionStatus.granted
                                ? '${allSongs.length} Local Tracks Indexed'
                                : 'Connect Your Local Music',
                            style: textTheme.titleLarge,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            libState.permissionStatus ==
                                    AudioPermissionStatus.granted
                                ? '100% offline • Zero cloud uploads • Tap to browse'
                                : 'Tap to grant audio read access and scan device storage',
                            style: textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (recentlyPlayed.isNotEmpty) ...[
                const SizedBox(height: AppConstants.spaceLg),
                _SectionHeader(
                  title: 'Recently Played',
                  count: recentlyPlayed.length,
                ),
                const SizedBox(height: AppConstants.spaceSm),
                _HorizontalSongRail(songs: recentlyPlayed),
              ],
              if (recentAlbums.isNotEmpty) ...[
                const SizedBox(height: AppConstants.spaceLg),
                _SectionHeader(
                  title: 'Recently Played Albums',
                  count: recentAlbums.length,
                ),
                const SizedBox(height: AppConstants.spaceSm),
                _HorizontalAlbumRail(albums: recentAlbums),
              ],
              if (recentlyAdded.isNotEmpty) ...[
                const SizedBox(height: AppConstants.spaceLg),
                _SectionHeader(
                  title: 'Recently Added',
                  count: recentlyAdded.length,
                ),
                const SizedBox(height: AppConstants.spaceSm),
                _HorizontalSongRail(songs: recentlyAdded),
              ],
              if (recommendations.isNotEmpty) ...[
                const SizedBox(height: AppConstants.spaceLg),
                _SectionHeader(
                  title: 'Recommended For You',
                  count: recommendations.length,
                ),
                const SizedBox(height: AppConstants.spaceSm),
                _HorizontalSongRail(songs: recommendations),
              ],
              if (smartPlaylists.isNotEmpty) ...[
                const SizedBox(height: AppConstants.spaceLg),
                _SectionHeader(
                  title: 'Smart Playlists',
                  count: smartPlaylists.length,
                ),
                const SizedBox(height: AppConstants.spaceSm),
                _SmartPlaylistRail(playlists: smartPlaylists),
              ],
              if (allSongs.isNotEmpty) ...[
                const SizedBox(height: AppConstants.spaceLg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Offline Listening Insights',
                      style: textTheme.titleLarge,
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.bar_chart_rounded, size: 18),
                      label: const Text('7-Day Report'),
                      onPressed: () => context.push(AppRoutes.insights),
                    ),
                  ],
                ),
                const SizedBox(height: AppConstants.spaceSm),
                GlassCard(
                  onTap: () => context.push(AppRoutes.insights),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _StatPill(label: 'Tracks', value: '${stats.totalTracks}'),
                      _StatPill(label: 'Plays', value: '${stats.totalPlays}'),
                      _StatPill(
                        label: 'Library',
                        value: formatDuration(stats.totalLibraryDurationMs),
                      ),
                      _StatPill(label: 'Top Format', value: stats.topFormat),
                    ],
                  ),
                ),
              ],
              if (favourites.isNotEmpty) ...[
                const SizedBox(height: AppConstants.spaceLg),
                _SectionHeader(
                  title: 'Favourite Tracks',
                  count: favourites.length,
                ),
                const SizedBox(height: AppConstants.spaceSm),
                GlassCard(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: List.generate(
                      favourites.take(4).length,
                      (i) => SongTile(
                        song: favourites[i],
                        queueContext: favourites,
                        queueIndex: i,
                      ),
                    ),
                  ),
                ),
              ],
              if (mostPlayed.isNotEmpty) ...[
                const SizedBox(height: AppConstants.spaceLg),
                _SectionHeader(
                  title: 'Most Played',
                  count: mostPlayed.length,
                ),
                const SizedBox(height: AppConstants.spaceSm),
                GlassCard(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: List.generate(
                      mostPlayed.take(4).length,
                      (i) => SongTile(
                        song: mostPlayed[i],
                        queueContext: mostPlayed,
                        queueIndex: i,
                      ),
                    ),
                  ),
                ),
              ],
              if (playlists.isNotEmpty) ...[
                const SizedBox(height: AppConstants.spaceLg),
                _SectionHeader(
                  title: 'Quick Playlists',
                  count: playlists.length,
                ),
                const SizedBox(height: AppConstants.spaceSm),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: playlists.take(6).map((pl) {
                    return ActionChip(
                      avatar: Icon(
                        Icons.queue_music_rounded,
                        size: 16,
                        color: vybe.accentPrimary,
                      ),
                      label: Text('${pl.name} (${pl.trackCount})'),
                      onPressed: () => showPlaylistDetailSheet(context, pl),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        Text('$count', style: Theme.of(context).textTheme.labelMedium),
      ],
    );
  }
}

class _HorizontalSongRail extends ConsumerWidget {
  const _HorizontalSongRail({required this.songs});

  final List<SongModel> songs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: 156,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: songs.length,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final song = songs[index];
          return SizedBox(
            width: 126,
            child: GlassCard(
              padding: const EdgeInsets.all(8),
              onTap: () => ref
                  .read(playbackControllerProvider.notifier)
                  .playSongs(songs, startIndex: index),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: ArtworkImage(
                      songId: song.id,
                      albumId: song.albumId,
                      size: 92,
                      borderRadius: 12,
                      iconSize: 32,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontSize: 13,
                        ),
                  ),
                  Text(
                    song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SmartPlaylistRail extends ConsumerWidget {
  const _SmartPlaylistRail({required this.playlists});

  final List<SmartPlaylistModel> playlists;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vybe = context.vybe;
    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: playlists.length,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final pl = playlists[index];
          return SizedBox(
            width: 176,
            child: GlassCard(
              padding: const EdgeInsets.all(12),
              onTap: () => ref
                  .read(playbackControllerProvider.notifier)
                  .playSongs(pl.songs, startIndex: 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 16,
                        color: vybe.accentPrimary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${pl.songs.length} tracks',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: vybe.accentPrimary,
                            ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    pl.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    pl.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: context.vybe.accentPrimary,
              ),
        ),
        const SizedBox(height: 2),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _HorizontalAlbumRail extends ConsumerWidget {
  const _HorizontalAlbumRail({required this.albums});

  final List<AlbumGroup> albums;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: 156,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: albums.length,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final album = albums[index];
          return SizedBox(
            width: 126,
            child: GlassCard(
              padding: const EdgeInsets.all(8),
              onTap: () => ref
                  .read(playbackControllerProvider.notifier)
                  .playSongs(album.songs, startIndex: 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: ArtworkImage(
                      songId: album.songs.first.id,
                      albumId: album.albumId,
                      size: 92,
                      borderRadius: 12,
                      iconSize: 32,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    album.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontSize: 13),
                  ),
                  Text(
                    '${album.artist} • ${album.songCount}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
