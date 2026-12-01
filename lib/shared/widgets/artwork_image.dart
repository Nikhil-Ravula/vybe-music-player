import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/services/music_scanner_service.dart';

/// Displays cached local album artwork with synchronous cache hits and bounded
/// decode dimensions (`cacheWidth`/`cacheHeight`) for smooth list scrolling.
class ArtworkImage extends ConsumerStatefulWidget {
  const ArtworkImage({
    super.key,
    required this.songId,
    this.albumId,
    this.size = 50,
    this.borderRadius = 12,
    this.iconSize = 24,
  });

  final int songId;
  final int? albumId;
  final double size;
  final double borderRadius;
  final double iconSize;

  @override
  ConsumerState<ArtworkImage> createState() => _ArtworkImageState();
}

class _ArtworkImageState extends ConsumerState<ArtworkImage> {
  Uint8List? _bytes;
  bool _resolved = false;
  int _requestToken = 0;

  @override
  void initState() {
    super.initState();
    _loadArt();
  }

  @override
  void didUpdateWidget(covariant ArtworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.songId != widget.songId ||
        oldWidget.albumId != widget.albumId) {
      _loadArt();
    }
  }

  void _loadArt() {
    final scanner = ref.read(musicScannerServiceProvider);
    if (scanner.hasCachedAlbumArt(widget.songId, widget.albumId)) {
      _bytes = scanner.getCachedAlbumArt(widget.songId, widget.albumId);
      _resolved = true;
      return;
    }

    _bytes = null;
    _resolved = false;
    final token = ++_requestToken;
    scanner.getAlbumArt(widget.songId, widget.albumId).then((bytes) {
      if (!mounted || token != _requestToken) return;
      setState(() {
        _bytes = bytes;
        _resolved = true;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final vybe = context.vybe;
    final radius = BorderRadius.circular(widget.borderRadius);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final decodePx = (widget.size * dpr).round().clamp(64, 512);

    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: (_resolved && _bytes != null && _bytes!.isNotEmpty)
            ? Image.memory(
                _bytes!,
                fit: BoxFit.cover,
                cacheWidth: decodePx,
                cacheHeight: decodePx,
                filterQuality: FilterQuality.low,
                gaplessPlayback: true,
                errorBuilder: (context, error, stackTrace) =>
                    _FallbackArt(vybe: vybe, iconSize: widget.iconSize),
              )
            : _FallbackArt(vybe: vybe, iconSize: widget.iconSize),
      ),
    );
  }
}

class _FallbackArt extends StatelessWidget {
  const _FallbackArt({required this.vybe, required this.iconSize});

  final VybeThemeTokens vybe;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            vybe.accentSecondary.withValues(alpha: 0.45),
            vybe.accentTertiary.withValues(alpha: 0.35),
            VybeColors.elevatedGlass,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Icon(
        Icons.music_note_rounded,
        color: vybe.accentPrimary.withValues(alpha: 0.9),
        size: iconSize,
      ),
    );
  }
}
