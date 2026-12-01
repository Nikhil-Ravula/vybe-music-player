import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';

/// Tactile futuristic icon control with optional active neon halo.
class NeonIconButton extends StatelessWidget {
  const NeonIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.active = false,
    this.primary = false,
    this.size = 44,
    this.iconSize = 22,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool active;
  final bool primary;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final vybe = context.vybe;

    final bgColor = primary
        ? vybe.accentPrimary
        : active
            ? vybe.accentPrimary.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.06);

    final fgColor = primary
        ? VybeColors.voidBlack
        : active
            ? vybe.accentPrimary
            : VybeColors.textPrimary;

    final button = AnimatedContainer(
      duration: AppConstants.animFast,
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bgColor,
        border: Border.all(
          color: primary || active
              ? vybe.accentPrimary.withValues(alpha: 0.7)
              : Colors.white.withValues(alpha: 0.10),
          width: 1.0,
        ),
        boxShadow: (primary || active)
            ? [
                BoxShadow(
                  color: vybe.accentPrimary.withValues(alpha: 0.30),
                  blurRadius: 14,
                  spreadRadius: -3,
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Icon(icon, color: fgColor, size: iconSize),
        ),
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

