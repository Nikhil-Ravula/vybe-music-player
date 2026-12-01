import 'package:flutter_test/flutter_test.dart';
import 'package:vybe_music/core/utils/lrc_parser.dart';

void main() {
  group('LRC Parser', () {
    test('parses synced timestamps, multi-timestamps, and offset tags', () {
      const sample = '''
[ti:Midnight Grid]
[ar:VYBE]
[offset:500]
[00:01.00]First line
[00:05.50][00:20.00]Chorus line
''';

      final parsed = parseLrcContent(sample);
      expect(parsed.isSynced, isTrue);
      expect(parsed.lines.length, 3);
      expect(parsed.lines[0].timeMs, 1500);
      expect(parsed.lines[0].text, 'First line');
      expect(parsed.lines[1].timeMs, 6000);
      expect(parsed.lines[2].timeMs, 20500);

      expect(findActiveLyricIndex(parsed.lines, 1000), -1);
      expect(findActiveLyricIndex(parsed.lines, 1500), 0);
      expect(findActiveLyricIndex(parsed.lines, 8000), 1);
      expect(findActiveLyricIndex(parsed.lines, 25000), 2);
    });

    test('falls back cleanly to unsynchronized plain text', () {
      const plain = 'Line one\nLine two\nLine three';
      final parsed = parseLrcContent(plain);
      expect(parsed.isSynced, isFalse);
      expect(parsed.lines.length, 3);
      expect(findActiveLyricIndex(parsed.lines, 1000), -1);
    });
  });
}

