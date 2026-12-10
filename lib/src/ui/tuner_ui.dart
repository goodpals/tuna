import 'package:hum/hum.dart';

import '../audio/pitch_smoother.dart';
import '../settings/tuner_settings.dart';
import 'ansi.dart';
import 'big_note.dart';
import 'frame.dart';
import 'level_meter.dart';

/// Snapshot of everything needed to render one frame of the tuner UI.
class const TunerViewState({
  required final String deviceName,
  required final int sampleRate,
  required final int channelCount,
  required final TunerSettings settings,
  required final SmoothedPitch? pitch,
  required final double rawClarity,
  required final MeterReading? meter,
  final String? errorMessage,
}) {
  /// Formatted channel label (e.g. `'Ch 1/4'`).
  String get channelLabel => 'Ch ${settings.channel + 1}/$channelCount';
}

/// Renders the chromatic tuner TUI into an ANSI string buffer.
class const TunerUi() {
  /// Formats a complete frame ready to write directly to `stdout`.
  String render(TunerViewState state, {int terminalWidth = 72}) {
    final frame = Frame(terminalWidth: terminalWidth);
    final pitch = state.pitch;
    final settings = state.settings;

    // Header
    final deviceLabel = truncateText(state.deviceName, frame.width - 34);
    final chInfo = state.channelCount > 1 ? ' · ${state.channelLabel}' : '';
    frame.splitLine(
      '$ansiBold$ansiCyan♫ TUNA$ansiReset  $ansiGray$deviceLabel$chInfo '
          '(${state.sampleRate} Hz)$ansiReset',
      '$ansiGray[q] Quit$ansiReset',
    );
    frame.topBorder();

    // Big Note Readout
    frame.boxLine();
    final noteText = pitch != null
        ? midiToNote(pitch.note.midi, useSharps: settings.useSharps)
        : '--';
    final noteColor = _noteColor(pitch);
    for (final row in renderBigNote(noteText)) {
      frame.boxCentered('$noteColor$ansiBold$row$ansiReset');
    }
    frame.boxLine();

    // Status / Frequency / Cents line
    if (pitch != null) {
      final sign = pitch.cents >= 0 ? '+' : '';
      final centsStr = '$sign${pitch.cents.toStringAsFixed(1)} c';
      final freqStr = '${pitch.frequency.toStringAsFixed(2)} Hz';
      final badge = _tuningBadge(pitch);
      final heldTag = pitch.isLive ? '' : ' $ansiGray(held)$ansiReset';
      frame.boxCentered(
        '$ansiWhite$freqStr$ansiReset   $noteColor$ansiBold$centsStr$ansiReset   '
        '$badge$heldTag',
      );
    } else {
      frame.boxCentered('${ansiGray}Play a note to tune...$ansiReset');
    }
    frame.boxLine();

    // Cents Needle Gauge (-50c .. +50c)
    final gaugeWidth = _odd(frame.innerWidth - 10);
    frame.boxCentered(_buildGaugePointerRow(pitch, gaugeWidth));
    frame.boxCentered(_buildGaugeTrackRow(pitch, gaugeWidth));
    frame.boxCentered(_buildGaugeLabelsRow(gaugeWidth));
    frame.boxLine();

    // Input Level Meter + Clarity
    frame.divider();
    final clarityPct = ((pitch?.clarity ?? state.rawClarity) * 100)
        .round()
        .clamp(0, 100);
    final meterBar = formatLevelMeter(
      state.meter?.mono,
      barWidth: (frame.innerWidth - 32).clamp(16, 36),
    );
    final clarityLabel =
        '$ansiGray Clarity$ansiReset ${clarityPct.toString().padLeft(3)}%';
    frame.boxLine('$meterBar  $clarityLabel');

    if (state.errorMessage case final err?) {
      frame.boxLine(
        '$ansiRed$ansiBold! ${truncateText(err, frame.innerWidth - 2)}$ansiReset',
      );
    }

    frame.bottomBorder();

    // Footer: passive status on the left, Settings action on the right
    final accidental = settings.useSharps ? '#' : 'b';
    final a4Text = settings.isDefaultA4
        ? '${ansiGray}A4 ${settings.a4.toStringAsFixed(0)}Hz$ansiReset'
        : '${ansiYellow}A4 ${settings.a4.toStringAsFixed(0)}Hz$ansiReset';
    frame.splitLine(
      '$a4Text  $ansiGray·  Gate ${settings.gateDb.toStringAsFixed(0)}dB  '
          '·  $accidental$ansiReset',
      '$ansiCyan[s]$ansiReset ${ansiGray}Settings$ansiReset',
    );

    return frame.build();
  }

  static String _noteColor(SmoothedPitch? pitch) {
    if (pitch == null || !pitch.isLive) return ansiGray;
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
    final pos = ((clamped + 50.0) / 100.0 * (gaugeWidth - 1)).round().clamp(
      0,
      gaugeWidth - 1,
    );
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

  static int _odd(int value) => value.isEven ? value - 1 : value;
}
