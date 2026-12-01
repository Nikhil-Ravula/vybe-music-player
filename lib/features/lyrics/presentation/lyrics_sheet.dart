import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/core/utils/library_utils.dart';
import 'package:vybe_music/core/utils/lrc_parser.dart';
import 'package:vybe_music/features/player/application/playback_controller.dart';
import 'package:vybe_music/services/lyrics_service.dart';
import 'package:vybe_music/shared/models/song_model.dart';
import 'package:vybe_music/shared/widgets/glass_card.dart';

/// Synchronized offline `.lrc` lyrics sheet with active line highlight,
/// auto-scroll, tap-to-seek, and Storage Access Framework `.lrc` picker.
class LyricsSheet extends ConsumerStatefulWidget {
  const LyricsSheet({super.key, required this.song});

  final SongModel song;

  @override
  ConsumerState<LyricsSheet> createState() => _LyricsSheetState();
}

class _LyricsSheetState extends ConsumerState<LyricsSheet> {
  final ScrollController _scrollController = ScrollController();
  ParsedLyrics _lyrics = const ParsedLyrics(lines: [], isSynced: false);
  bool _loading = true;
  int _lastActiveIdx = -1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant LyricsSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id) {
      _lastActiveIdx = -1;
      _load();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final loaded =
        await ref.read(lyricsServiceProvider).loadForSong(widget.song);
    if (mounted) {
      setState(() {
        _lyrics = loaded;
        _loading = false;
      });
    }
  }

  Future<void> _pickLrc() async {
    final loaded =
        await ref.read(lyricsServiceProvider).pickAndAttachLrc(widget.song.id);
    if (loaded != null && mounted) {
      setState(() {
        _lyrics = loaded;
        _lastActiveIdx = -1;
      });
    }
  }

  void _scrollToActive(int index) {
    if (index < 0 || !_scrollController.hasClients) return;
    final targetOffset = (index * 56.0 - 120.0).clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    _scrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;
    final positionMs = ref.watch(
      playbackControllerProvider.select((s) => s.positionMs),
    );
    final pbCtrl = ref.read(playbackControllerProvider.notifier);

    final activeIdx = _lyrics.isSynced
        ? findActiveLyricIndex(_lyrics.lines, positionMs)
        : -1;
    if (activeIdx != _lastActiveIdx) {
      _lastActiveIdx = activeIdx;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToActive(activeIdx);
      });
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.74,
      maxChildSize: 0.94,
      builder: (context, _) {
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
                        Text('Lyrics', style: textTheme.headlineSmall),
                        Text(
                          widget.song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.file_open_rounded, size: 18),
                    label: const Text('Load .lrc'),
                    onPressed: _pickLrc,
                  ),
                  if (_lyrics.lines.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                      tooltip: 'Clear attached lyrics',
                      onPressed: () async {
                        await ref
                            .read(lyricsServiceProvider)
                            .clearForSong(widget.song.id);
                        if (mounted) {
                          setState(() {
                            _lyrics =
                                const ParsedLyrics(lines: [], isSynced: false);
                          });
                        }
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _lyrics.lines.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(AppConstants.spaceLg),
                          child: Center(
                            child: GlassCard(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.lyrics_outlined,
                                    size: 44,
                                    color: vybe.accentPrimary,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'No Local Lyrics Found',
                                    style: textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'VYBE works 100% offline. Attach a local .lrc '
                                    'file from your phone to enable synchronized lyrics.',
                                    style: textTheme.bodySmall,
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 14),
                                  FilledButton.icon(
                                    icon: const Icon(Icons.upload_file_rounded),
                                    label: const Text('Select .lrc File'),
                                    onPressed: _pickLrc,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppConstants.spaceMd,
                            vertical: AppConstants.spaceMd,
                          ),
                          itemCount: _lyrics.lines.length,
                          itemBuilder: (context, index) {
                            final line = _lyrics.lines[index];
                            final active = index == activeIdx;
                            return InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: line.isSynced
                                  ? () => pbCtrl.seekTo(line.timeMs)
                                  : null,
                              child: AnimatedContainer(
                                duration: AppConstants.animFast,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                                decoration: active
                                    ? BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        color: vybe.accentPrimary
                                            .withValues(alpha: 0.14),
                                      )
                                    : null,
                                child: Row(
                                  children: [
                                    if (line.isSynced) ...[
                                      SizedBox(
                                        width: 44,
                                        child: Text(
                                          formatDuration(line.timeMs),
                                          style: textTheme.labelSmall?.copyWith(
                                            color: active
                                                ? vybe.accentPrimary
                                                : VybeColors.textMuted,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    Expanded(
                                      child: Text(
                                        line.text,
                                        style: (active
                                                ? textTheme.titleLarge
                                                : textTheme.bodyLarge)
                                            ?.copyWith(
                                          color: active
                                              ? vybe.accentPrimary
                                              : VybeColors.textSecondary,
                                          fontWeight: active
                                              ? FontWeight.w700
                                              : FontWeight.w400,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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

