import 'package:hum/hum.dart';

import 'ansi.dart';

/// Formats a compact peak input level meter bar with dBFS readout and optional
/// clipping indicator.
String formatLevelMeter(
  ChannelLevel? level, {
  required int barWidth,
}) {
  const minDb = -60.0;
  final db = level?.peakDb ?? -120.0;
  final normalized = ((db - minDb) / -minDb).clamp(0.0, 1.0);
  final filled = (normalized * barWidth).round();

  final bar = StringBuffer();
  for (int i = 0; i < barWidth; i++) {
    if (i < filled) {
      final frac = i / barWidth;
      final color = frac > 0.88
          ? ansiRed
          : frac > 0.70
          ? ansiYellow
          : ansiGreen;
      bar.write('$color|$ansiReset');
    } else {
      bar.write('$ansiGray·$ansiReset');
    }
  }

  final dbLabel = db <= -65.0
      ? '  -∞ dB'
      : '${db.toStringAsFixed(1).padLeft(5)} dB';
  final clipTag = (level?.clipped ?? false)
      ? ' $ansiRed${ansiBold}CLIP$ansiReset'
      : '';
  return '${ansiGray}IN$ansiReset $bar $dbLabel$clipTag';
}
