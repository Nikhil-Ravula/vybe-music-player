import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/features/visualizer/painters/canvas_visualizers.dart';
import 'package:vybe_music/features/visualizer/visualizer_controller.dart';
import 'package:vybe_music/shared/models/song_model.dart';
import 'package:vybe_music/shared/widgets/artwork_image.dart';

/// Renders GLSL fragment shaders (Dynamic Neon Waves, 3D Tunnel, Holographic Disc)
/// fed with live PCM/FFT band uniforms, with a graceful CustomPainter fallback
/// if a device GPU fails to compile the shader.
class ShaderVisualizerView extends StatefulWidget {
  const ShaderVisualizerView({
    super.key,
    required this.shaderAsset,
    required this.engine,
    required this.palette,
    this.useTunnelPhase = false,
  });

  final String shaderAsset;
  final VisualizerEngine engine;
  final VisualizerPalette palette;
  final bool useTunnelPhase;

  @override
  State<ShaderVisualizerView> createState() => _ShaderVisualizerViewState();
}

class _ShaderVisualizerViewState extends State<ShaderVisualizerView> {
  ui.FragmentProgram? _program;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _loadProgram();
  }

  @override
  void didUpdateWidget(covariant ShaderVisualizerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shaderAsset != widget.shaderAsset) {
      _program = null;
      _failed = false;
      _loadProgram();
    }
  }

  Future<void> _loadProgram() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(widget.shaderAsset);
      if (mounted) {
        setState(() => _program = program);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _failed = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return CustomPaint(
        painter: CircularSpectrum3DPainter(
          engine: widget.engine,
          palette: widget.palette,
        ),
        child: const SizedBox.expand(),
      );
    }
    final program = _program;
    if (program == null) {
      return const SizedBox.expand();
    }
    return CustomPaint(
      painter: _FragmentShaderPainter(
        program: program,
        engine: widget.engine,
        palette: widget.palette,
        useTunnelPhase: widget.useTunnelPhase,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _FragmentShaderPainter extends CustomPainter {
  _FragmentShaderPainter({
    required this.program,
    required this.engine,
    required this.palette,
    required this.useTunnelPhase,
  }) : super(repaint: engine);

  final ui.FragmentProgram program;
  final VisualizerEngine engine;
  final VisualizerPalette palette;
  final bool useTunnelPhase;
  ui.FragmentShader? _shader;
  final Paint _paint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final shader = _shader ??= program.fragmentShader();
    final frame = engine.frame;

    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);
    shader.setFloat(
      2,
      useTunnelPhase ? engine.tracker.tunnelPhase : engine.tracker.phaseTime,
    );
    shader.setFloat(3, frame.bass);
    shader.setFloat(4, frame.mid);
    shader.setFloat(5, frame.treble);
    shader.setFloat(6, frame.beatImpulse);
    shader.setFloat(7, engine.intensity);

    shader.setFloat(8, palette.primary.r);
    shader.setFloat(9, palette.primary.g);
    shader.setFloat(10, palette.primary.b);

    shader.setFloat(11, palette.secondary.r);
    shader.setFloat(12, palette.secondary.g);
    shader.setFloat(13, palette.secondary.b);

    shader.setFloat(14, palette.tertiary.r);
    shader.setFloat(15, palette.tertiary.g);
    shader.setFloat(16, palette.tertiary.b);

    _paint.shader = shader;
    canvas.drawRect(Offset.zero & size, _paint);
  }

  @override
  bool shouldRepaint(covariant _FragmentShaderPainter oldDelegate) =>
      oldDelegate.program != program ||
      oldDelegate.palette != palette ||
      oldDelegate.engine != engine ||
      oldDelegate.useTunnelPhase != useTunnelPhase;
}

/// 7. Holographic Rotating Album Artwork combining GPU holographic rings with
/// a 3D perspective-tilted rotating vinyl/album disc reactive to bass & beats.
class HolographicArtworkVisualizer extends StatelessWidget {
  const HolographicArtworkVisualizer({
    super.key,
    required this.engine,
    required this.palette,
    required this.song,
  });

  final VisualizerEngine engine;
  final VisualizerPalette palette;
  final SongModel? song;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ShaderVisualizerView(
          shaderAsset: 'assets/shaders/holographic_disc.frag',
          engine: engine,
          palette: palette,
        ),
        Center(
          child: ListenableBuilder(
            listenable: engine,
            builder: (context, child) {
              final frame = engine.frame;
              final scale = 1.0 + frame.bass * 0.10 + frame.beatImpulse * 0.08;
              final tiltX = math.sin(engine.tracker.phaseTime * 0.7) * 0.14 * engine.intensity;
              final tiltY = math.cos(engine.tracker.phaseTime * 0.5) * 0.14 * engine.intensity;
              final matrix = Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateX(tiltX)
                ..rotateY(tiltY);

              return Transform(
                alignment: Alignment.center,
                transform: matrix,
                child: Transform.scale(
                  scale: scale,
                  child: Transform.rotate(
                    angle: engine.tracker.discRotation,
                    child: child,
                  ),
                ),
              );
            },
            child: Container(
              width: 196,
              height: 196,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(
                  colors: [
                    palette.primary,
                    palette.secondary,
                    palette.tertiary,
                    palette.primary,
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: palette.primary.withValues(alpha: 0.45),
                    blurRadius: 28,
                  ),
                ],
              ),
              child: ClipOval(
                child: song != null
                    ? ArtworkImage(
                        songId: song!.id,
                        albumId: song!.albumId,
                        size: 184,
                        borderRadius: 92,
                        iconSize: 64,
                      )
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            colors: [
                              palette.primary.withValues(alpha: 0.5),
                              const Color(0xFF0A0F1F),
                            ],
                          ),
                        ),
                        child: Icon(
                          Icons.album_rounded,
                          size: 72,
                          color: palette.primary,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

