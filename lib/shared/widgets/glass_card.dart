import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';

/// Futuristic glassmorphic surface with subtle border illumination.
/// Uses lightweight translucent gradient layering by default so scrolling lists
/// stay smooth (60/120 FPS); [useBlur] is reserved for static non-scrolling overlays.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppConstants.spaceMd),
    this.margin,
    this.borderRadius = AppConstants.radiusMd,
    this.glow = false,
    this.useBlur = false,
    this.onTap,
    this.borderColor,
    this.backgroundColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final bool glow;
  final bool useBlur;
  final VoidCallback? onTap;
  final Color? borderColor;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final vybe = context.vybe;
    final radius = BorderRadius.circular(borderRadius);
    final effectiveBorder = borderColor ??
        (glow
            ? vybe.accentPrimary.withValues(alpha: 0.48)
            : vybe.glassBorder);
    final effectiveFill = backgroundColor ?? vybe.glassFill;

    Widget content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: effectiveFill,
        gradient: backgroundColor == null
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  effectiveFill.withValues(alpha: 0.88),
                  vybe.backgroundElevated.withValues(alpha: 0.86),
                ],
              )
            : null,
        borderRadius: radius,
        border: Border.all(color: effectiveBorder, width: glow ? 1.2 : 0.9),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: vybe.accentPrimary.withValues(alpha: 0.16),
                  blurRadius: 16,
                  spreadRadius: -4,
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );

    if (useBlur && vybe.enableBlur) {
      content = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: content,
        ),
      );
    }

    if (onTap != null) {
      content = Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          splashColor: vybe.accentPrimary.withValues(alpha: 0.14),
          highlightColor: vybe.accentPrimary.withValues(alpha: 0.06),
          onTap: onTap,
          child: content,
        ),
      );
    }

    if (margin != null) {
      return Padding(padding: margin!, child: content);
    }
    return content;
  }
}
