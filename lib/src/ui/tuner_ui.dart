import 'package:hum/hum.dart';

import '../audio/pitch_smoother.dart';
import 'ansi.dart';
import 'big_note.dart';

/// Snapshot of everything needed to render one frame of the tuner UI.
class const TunerViewState({
  required final String deviceName,
  required final int sampleRate,
  required final int channel,
  required final int channelCount,
  required final double a4,
  required final double gateDb,
  required final bool useSharps,
  required final SmoothedPitch? pitch,
  required final double rawClarity,
  required final MeterReading? meter,
  final String? errorMessage,
}) {
  /// Formatted channel label (e.g. `'Ch 1/2'`).
  String get channelLabel => 'Ch ${channel + 1}/$channelCount';
}

/// Renders the chromatic tuner TUI into an ANSI string buffer.
class TunerUi {
  static const int _minWidth = 60;
  static const int _maxWidth = 76;

  /// Formats a complete frame ready to write directly to `stdout`.
  String render(TunerViewState state, {int terminalWidth = 72}) {
    final width = terminalWidth.clamp(_minWidth, _maxWidth);
    final innerWidth = width - 4; // ' │ ' + content + ' │'

    final buf = StringBuffer()..write(ansiCursorHome);

    void line(String text) => buf.writeln('$text$ansiClearToEndOfLine');

    void boxLine(String content) {
      final pad = innerWidth - visibleLength(content);
      final rightPad = pad > 0 ? ' ' * pad : '';
      line(' $ansiGray│$ansiReset $content$rightPad $ansiGray│$ansiReset');
    }

    final pitch = state.pitch;

    // 1. Header
    final deviceLabel = _truncate(state.deviceName, width - 34);
    final chInfo = state.channelCount > 1 ? ' · ${state.channelLabel}' : '';
    final headerLeft =
        '$ansiBold$ansiCyan♫ TUNA$ansiReset  $ansiGray$deviceLabel$chInfo '
        '(${state.sampleRate} Hz)$ansiReset';
    final headerRight = '$ansiGray[q] Quit$ansiReset';
    final headerGap = (width - 2) -
        visibleLength(headerLeft) -
        visibleLength(headerRight);
    line(' $headerLeft${' ' * (headerGap > 1 ? headerGap : 1)}$headerRight');
    line(' $ansiGray┌${'─' * (width - 2)}┐$ansiReset');

    // 2. Big Note Readout
    boxLine('');
    final noteText = pitch != null
        ? midiToNote(pitch.note.midi, useSharps: state.useSharps)
        : '--';
    final noteColor = _noteColor(pitch);
    final bigRows = renderBigNote(noteText);
    for (final row in bigRows) {
      boxLine(centerAnsi('$noteColor$ansiBold$row$ansiReset', innerWidth));
    }
    boxLine('');

    // 3. Status / Frequency / Cents line
    if (pitch != null) {
      final sign = pitch.cents >= 0 ? '+' : '';
      final centsStr = '$sign${pitch.cents.toStringAsFixed(1)} c';
      final freqStr = '${pitch.frequency.toStringAsFixed(2)} Hz';
      final badge = _tuningBadge(pitch);
      final heldTag = pitch.isLive ? '' : ' $ansiGray(held)$ansiReset';
      boxLine(
        centerAnsi(
          '$ansiWhite$freqStr$ansiReset   $noteColor$ansiBold$centsStr$ansiReset   $badge$heldTag',
          innerWidth,
        ),
      );
    } else {
      boxLine(
        centerAnsi('${ansiGray}Play a note to tune...$ansiReset', innerWidth),
      );
    }
    boxLine('');

    // 4. Cents Needle Gauge (-50c .. +50c)
    final gaugeWidth = _odd(innerWidth - 10);
    boxLine(centerAnsi(_buildGaugePointerRow(pitch, gaugeWidth), innerWidth));
    boxLine(centerAnsi(_buildGaugeTrackRow(pitch, gaugeWidth), innerWidth));
    boxLine(centerAnsi(_buildGaugeLabelsRow(gaugeWidth), innerWidth));
    boxLine('');

    // 5. Divider inside box
    line(' $ansiGray├${'─' * (width - 2)}┤$ansiReset');

    // 6. Input Level Meter + Clarity
    final clarityPct =
        ((pitch?.clarity ?? state.rawClarity) * 100).round().clamp(0, 100);
    final meterBar = _formatLevelMeter(
      state.meter?.mono,
      barWidth: (innerWidth - 32).clamp(16, 36),
    );
    final clarityLabel = '$ansiGray Clarity$ansiReset '
        '${clarityPct.toString().padLeft(3)}%';
    boxLine('$meterBar  $clarityLabel');

    // Optional error banner
    if (state.errorMessage case final err?) {
      boxLine('$ansiRed$ansiBold! ${_truncate(err, innerWidth - 2)}$ansiReset');
    }

    line(' $ansiGray└${'─' * (width - 2)}┘$ansiReset');

    // 7. Footer with live controls & settings
    final accidental = state.useSharps ? '#' : 'b';
    final chHint = state.channelCount > 1
        ? '  $ansiCyan[c]$ansiReset ${state.channelLabel}'
        : '';
    line(
      ' $ansiGray$ansiCyan[a/A]$ansiReset A4 ${state.a4.toStringAsFixed(0)}Hz'
      '  $ansiCyan[g/G]$ansiReset Gate ${state.gateDb.toStringAsFixed(0)}dB'
      '  $ansiCyan[b]$ansiReset $accidental'
      '$chHint',
    );

    buf.write(ansiClearToEndOfScreen);
    return buf.toString();
  }

  static String _noteColor(SmoothedPitch? pitch) {
    if (pitch == null) return ansiGray;
    if (!pitch.isLive) return ansiGray;
    final absCents = pitch.cents.abs();
    if (absCents <= pitch.inTuneThresholdCents) return ansiGreen;
    if (absCents <= 12.0) return ansiYellow;
    return ansiRed;
  }

  static String _tuningBadge(SmoothedPitch pitch) {
    if (!pitch.isLive) return '$ansiGray· · ·$ansiReset';
    if (pitch.isInTune) return '$ansiGreen$ansiBold● IN TUNE$ansiReset';
    if (pitch.cents < 0) return '$ansiYellow▼ FLAT$ansiReset';
    return '$ansiYellow▲ SHARP$ansiReset';
  }

  static String _buildGaugePointerRow(SmoothedPitch? pitch, int gaugeWidth) {
    final center = gaugeWidth ~/ 2;
    if (pitch == null) {
      return '${' ' * center}$ansiGray▽$ansiReset${' ' * center}';
    }

    final clamped = pitch.cents.clamp(-50.0, 50.0);
    final pos = ((clamped + 50.0) / 100.0 * (gaugeWidth - 1))
        .round()
        .clamp(0, gaugeWidth - 1);
    final color = _noteColor(pitch);
    final left = ' ' * pos;
    final right = ' ' * (gaugeWidth - 1 - pos);
    return '$left$color$ansiBold▼$ansiReset$right';
  }

  static String _buildGaugeTrackRow(SmoothedPitch? pitch, int gaugeWidth) {
    final center = gaugeWidth ~/ 2;
    final quarter = gaugeWidth ~/ 4;
    final inTune = pitch != null && pitch.isLive && pitch.isInTune;
    final needlePos = pitch == null
        ? -1
        : ((pitch.cents.clamp(-50.0, 50.0) + 50.0) / 100.0 * (gaugeWidth - 1))
            .round()
            .clamp(0, gaugeWidth - 1);
    final needleColor = _noteColor(pitch);

    final buf = StringBuffer();
    for (int i = 0; i < gaugeWidth; i++) {
      if (i == needlePos) {
        buf.write('$needleColor$ansiBold●$ansiReset');
      } else if (i == center) {
        final centerColor = inTune ? ansiGreen : ansiWhite;
        buf.write('$centerColor$ansiBold┃$ansiReset');
      } else if (i == center - 1 || i == center + 1) {
        buf.write(inTune ? '$ansiGreen═$ansiReset' : '$ansiGray─$ansiReset');
      } else if (i == 0 ||
          i == gaugeWidth - 1 ||
          i == quarter ||
          i == gaugeWidth - 1 - quarter) {
        buf.write('$ansiGray┼$ansiReset');
      } else {
        buf.write('$ansiGray─$ansiReset');
      }
    }
    return buf.toString();
  }

  static String _buildGaugeLabelsRow(int gaugeWidth) {
    final buf = List<String>.filled(gaugeWidth, ' ');
    void place(int index, String label) {
      final start = index.clamp(0, gaugeWidth - label.length);
      for (int i = 0; i < label.length; i++) {
        buf[start + i] = label[i];
      }
    }

    final center = gaugeWidth ~/ 2;
    final quarter = gaugeWidth ~/ 4;
    place(0, '-50');
    place(quarter - 1, '-25');
    place(center, '0');
    place(gaugeWidth - 1 - quarter - 1, '+25');
    place(gaugeWidth - 3, '+50');

    return '$ansiGray${buf.join()}$ansiReset';
  }

  static String _formatLevelMeter(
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

  static int _odd(int value) => value.isEven ? value - 1 : value;

  static String _truncate(String text, int maxLen) {
    if (maxLen <= 1) return '';
    if (text.length <= maxLen) return text;
    return '${text.substring(0, maxLen - 1)}…';
  }
}
