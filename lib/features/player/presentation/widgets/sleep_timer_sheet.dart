import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vybe_music/core/constants/app_constants.dart';
import 'package:vybe_music/core/theme/vybe_theme.dart';
import 'package:vybe_music/core/utils/library_utils.dart';
import 'package:vybe_music/features/player/application/playback_controller.dart';

/// Sleep timer selection sheet handled inside background MusicService.
class SleepTimerSheet extends ConsumerWidget {
  const SleepTimerSheet({super.key});

  static const _durations = [10, 15, 30, 45, 60, 90];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pb = ref.watch(playbackControllerProvider);
    final controller = ref.read(playbackControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;
    final vybe = context.vybe;
    final active = pb.sleepTimerRemainingMs > 0 || pb.sleepAfterCurrentTrack;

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
          Text('Sleep Timer', style: textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            pb.sleepAfterCurrentTrack
                ? 'Active: pauses after current track finishes'
                : pb.sleepTimerRemainingMs > 0
                    ? 'Active: ${formatDuration(pb.sleepTimerRemainingMs)} remaining'
                    : 'Gently fades out audio and pauses playback automatically',
            style: textTheme.bodyMedium?.copyWith(
              color: active ? vybe.accentPrimary : null,
            ),
          ),
          const SizedBox(height: AppConstants.spaceMd),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ..._durations.map(
                (mins) => ActionChip(
                  label: Text('$mins min'),
                  onPressed: () {
                    controller.setSleepTimer(minutes: mins);
                    Navigator.pop(context);
                  },
                ),
              ),
              ActionChip(
                avatar: const Icon(Icons.music_off_rounded, size: 16),
                label: const Text('End of Track'),
                onPressed: () {
                  controller.setSleepTimer(endOfTrack: true);
                  Navigator.pop(context);
                },
              ),
            ],
          ),
          if (active) ...[
            const SizedBox(height: AppConstants.spaceMd),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.timer_off_rounded),
                label: const Text('Cancel Sleep Timer'),
                onPressed: () {
                  controller.cancelSleepTimer();
                  Navigator.pop(context);
                },
              ),
            ),
          ],
        ],
        ),
      ),
    );
  }
}

