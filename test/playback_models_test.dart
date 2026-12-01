import 'package:flutter_test/flutter_test.dart';
import 'package:vybe_music/shared/models/playback_models.dart';

void main() {
  group('PlaybackModels', () {
    test('VybeRepeatMode wire conversion handles all modes', () {
      expect(VybeRepeatMode.fromWire('one'), VybeRepeatMode.one);
      expect(VybeRepeatMode.fromWire('all'), VybeRepeatMode.all);
      expect(VybeRepeatMode.fromWire('off'), VybeRepeatMode.off);
      expect(VybeRepeatMode.fromWire(null), VybeRepeatMode.off);
    });

    test('AudioEffectsState.fromMap parses bands and presets cleanly', () {
      final state = AudioEffectsState.fromMap({
        'eqSupported': true,
        'eqEnabled': true,
        'minMb': -1500,
        'maxMb': 1500,
        'activePreset': 'Deep Bass',
        'bassBoostSupported': true,
        'bassBoostStrength': 450,
        'normalizationSupported': true,
        'normalizationEnabled': true,
        'bands': [
          {'index': 0, 'centerHz': 60, 'levelMb': 600},
          {'index': 1, 'centerHz': 1000, 'levelMb': -100},
        ],
      });

      expect(state.eqSupported, isTrue);
      expect(state.eqEnabled, isTrue);
      expect(state.activePreset, 'Deep Bass');
      expect(state.bassBoostStrength, 450);
      expect(state.bands.length, 2);
      expect(state.bands[0].formattedFreq, '60Hz');
      expect(state.bands[1].formattedFreq, '1.0kHz');
    });

    test('PlaybackStateModel computes bounded progress safely', () {
      const s1 = PlaybackStateModel(positionMs: 60000, durationMs: 120000);
      expect(s1.progress, 0.5);

      const s2 = PlaybackStateModel(positionMs: 5000, durationMs: 0);
      expect(s2.progress, 0.0);
    });
  });
}

