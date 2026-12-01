import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/theme/vybe_colors.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/features/visualizer/visualizer_controller.dart';
import 'package:vybe_music/shared/widgets/glass_card.dart';
import 'package:vybe_music/shared/widgets/vybe_background.dart';
import 'package:vybe_music/shared/widgets/vybe_mini_player.dart';

/// Tracks the currently visible shell tab so background tabs (like Visualizer)
/// immediately pause GPU rendering and native FFT computation when off-screen.
class ActiveShellTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setIndex(int index) {
    if (state != index) state = index;
  }
}

final activeShellTabProvider =
    NotifierProvider<ActiveShellTabNotifier, int>(ActiveShellTabNotifier.new);

/// Main navigation shell hosting the 5 primary destinations, persistent
/// mini-player, and glassmorphic futuristic bottom bar.
class VybeNavShell extends ConsumerStatefulWidget {
  const VybeNavShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<VybeNavShell> createState() => _VybeNavShellState();
}

class _VybeNavShellState extends ConsumerState<VybeNavShell> {
  static const _destinations = [
    (label: 'Home', icon: Icons.home_rounded),
    (label: 'Library', icon: Icons.library_music_rounded),
    (label: 'Visualizer', icon: Icons.blur_on_rounded),
    (label: 'Playlists', icon: Icons.queue_music_rounded),
    (label: 'Settings', icon: Icons.tune_rounded),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(activeShellTabProvider.notifier)
            .setIndex(widget.navigationShell.currentIndex);
      }
    });
  }

  @override
  void didUpdateWidget(covariant VybeNavShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(activeShellTabProvider.notifier)
            .setIndex(widget.navigationShell.currentIndex);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final vybe = context.vybe;
    final currentIndex = widget.navigationShell.currentIndex;
    final visFullScreen = ref.watch(
      visualizerSettingsProvider.select((s) => s.fullScreen),
    );
    final hideBottomChrome = currentIndex == 2 && visFullScreen;

    return VybeBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: RepaintBoundary(child: widget.navigationShell),
        bottomNavigationBar: hideBottomChrome
            ? null
            : RepaintBoundary(
                child: SafeArea(
                  top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (currentIndex != 2) const VybeMiniPlayer(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppConstants.spaceMd,
                        0,
                        AppConstants.spaceMd,
                        AppConstants.spaceSm,
                      ),
                      child: GlassCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                        borderRadius: AppConstants.radiusLg,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: List.generate(_destinations.length, (index) {
                            final dest = _destinations[index];
                            final selected = index == currentIndex;
                            return Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  AppConstants.radiusMd,
                                ),
                                onTap: () {
                                  ref
                                      .read(activeShellTabProvider.notifier)
                                      .setIndex(index);
                                  widget.navigationShell.goBranch(
                                    index,
                                    initialLocation: index == currentIndex,
                                  );
                                },
                                child: AnimatedContainer(
                                  duration: AppConstants.animFast,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      AppConstants.radiusMd,
                                    ),
                                    color: selected
                                        ? vybe.accentPrimary
                                            .withValues(alpha: 0.14)
                                        : Colors.transparent,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        dest.icon,
                                        size: 22,
                                        color: selected
                                            ? vybe.accentPrimary
                                            : VybeColors.textMuted,
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        dest.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: selected
                                                  ? vybe.accentPrimary
                                                  : VybeColors.textMuted,
                                              fontWeight: selected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ),
    );
  }
}
