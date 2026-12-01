/// A single lyric line with optional millisecond timestamp.
class LrcLine {
  const LrcLine({
    required this.timeMs,
    required this.text,
    this.isSynced = true,
  });

  final int timeMs;
  final String text;
  final bool isSynced;
}

class ParsedLyrics {
  const ParsedLyrics({
    required this.lines,
    required this.isSynced,
  });

  final List<LrcLine> lines;
  final bool isSynced;
}

/// Parses standard `.lrc` files (including multi-timestamp lines and `[offset:ms]`)
/// or falls back cleanly to plain unsynchronized lyrics.
ParsedLyrics parseLrcContent(String rawContent) {
  final trimmed = rawContent.trim();
  if (trimmed.isEmpty) {
    return const ParsedLyrics(lines: [], isSynced: false);
  }

  final timestampRegex = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
  final offsetRegex = RegExp(r'^\[offset:([+-]?\d+)\]$', caseSensitive: false);

  var offsetMs = 0;
  final syncedLines = <LrcLine>[];
  final plainLines = <LrcLine>[];

  for (final rawLine in trimmed.split(RegExp(r'\r?\n'))) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;

    final offsetMatch = offsetRegex.firstMatch(line);
    if (offsetMatch != null) {
      offsetMs = int.tryParse(offsetMatch.group(1) ?? '0') ?? 0;
      continue;
    }

    final matches = timestampRegex.allMatches(line).toList();
    if (matches.isEmpty) {
      // Skip metadata tags like [ar:...], [ti:...], [al:...]
      if (RegExp(r'^\[[a-zA-Z]+:.*\]$').hasMatch(line)) continue;
      plainLines.add(LrcLine(timeMs: 0, text: line, isSynced: false));
      continue;
    }

    final lyricText = line.replaceAll(timestampRegex, '').trim();
    if (lyricText.isEmpty) continue;

    for (final m in matches) {
      final mins = int.tryParse(m.group(1) ?? '0') ?? 0;
      final secs = int.tryParse(m.group(2) ?? '0') ?? 0;
      final fracStr = m.group(3) ?? '0';
      var millis = int.tryParse(fracStr) ?? 0;
      if (fracStr.length == 1) {
        millis *= 100;
      } else if (fracStr.length == 2) {
        millis *= 10;
      }
      final totalMs = (mins * 60_000 + secs * 1000 + millis + offsetMs)
          .clamp(0, 86_400_000);
      syncedLines.add(LrcLine(timeMs: totalMs, text: lyricText, isSynced: true));
    }
  }

  if (syncedLines.isNotEmpty) {
    syncedLines.sort((a, b) => a.timeMs.compareTo(b.timeMs));
    return ParsedLyrics(lines: syncedLines, isSynced: true);
  }

  return ParsedLyrics(lines: plainLines, isSynced: false);
}

/// Binary searches the active lyric index for [positionMs]. Returns -1 if before first line.
int findActiveLyricIndex(List<LrcLine> lines, int positionMs) {
  if (lines.isEmpty || !lines.first.isSynced) return -1;
  if (positionMs < lines.first.timeMs) return -1;

  var low = 0;
  var high = lines.length - 1;
  var result = 0;

  while (low <= high) {
    final mid = (low + high) >>> 1;
    if (lines[mid].timeMs <= positionMs) {
      result = mid;
      low = mid + 1;
    } else {
      high = mid - 1;
    }
  }
  return result;
}

