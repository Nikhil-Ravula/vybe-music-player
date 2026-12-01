import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';

/// Atmospheric midnight-blue & void-black gradient background with subtle
/// accent depth. Uses zero continuous timers to preserve battery.
class VybeBackground extends StatelessWidget {
  const VybeBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final vybe = context.vybe;
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: vybe.backgroundBase,
          gradient: RadialGradient(
            center: const Alignment(-0.85, -0.9),
            radius: 1.35,
            colors: [
              vybe.accentSecondary.withValues(alpha: 0.14),
              vybe.backgroundElevated.withValues(alpha: 0.72),
              vybe.backgroundBase,
            ],
            stops: const [0.0, 0.45, 1.0],
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.95, 0.85),
              radius: 1.1,
              colors: [
                vybe.accentTertiary.withValues(alpha: 0.10),
                Colors.transparent,
              ],
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

