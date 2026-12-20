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

  /// Optional header channel suffix when the device exposes multiple channels.
  String get channelSuffix => channelCount > 1 ? ' · $channelLabel' : '';

  /// Display note name for the current pitch, or `'--'` when idle.
  String get noteText => pitch != null
      ? midiToNote(pitch!.note.midi, useSharps: settings.useSharps)
      : '--';

  /// Pitch detection clarity as a `0..100` integer percentage.
  int get clarityPercent =>
      ((pitch?.clarity ?? rawClarity) * 100).round().clamp(0, 100);
}

/// Renders the chromatic tuner TUI into an ANSI string buffer.
class const TunerUi() {
  /// Formats a complete frame ready to write directly to `stdout`.
  String render(TunerViewState state, {int terminalWidth = 72}) {
    final frame = Frame(terminalWidth: terminalWidth);
    _renderHeader(frame, state);
    frame.topBorder();
    _renderNote(frame, state);
    _renderStatus(frame, state);
    _renderGauge(frame, state);
    frame.divider();
    _renderMeter(frame, state);
    frame.bottomBorder();
    _renderFooter(frame, state);
    return frame.build();
  }

  static void _renderHeader(Frame frame, TunerViewState state) {
    final deviceLabel = truncateText(state.deviceName, frame.width - 34);
    frame.splitLine(
      '$ansiBold$ansiCyan♫ TUNA$ansiReset  $ansiGray$deviceLabel'
          '${state.channelSuffix} (${state.sampleRate} Hz)$ansiReset',
      '$ansiGray[q] Quit$ansiReset',
    );
  }

  static void _renderNote(Frame frame, TunerViewState state) {
    final noteColor = _noteColor(state.pitch);
    frame.boxLine();
    for (final row in renderBigNote(state.noteText)) {
      frame.boxCentered('$noteColor$ansiBold$row$ansiReset');
    }
    frame.boxLine();
  }

  static void _renderStatus(Frame frame, TunerViewState state) {
    final pitch = state.pitch;
    if (pitch != null) {
      final noteColor = _noteColor(pitch);
      final heldTag = pitch.isLive ? '' : ' $ansiGray(held)$ansiReset';
      frame.boxCentered(
        '$ansiWhite${pitch.frequencyLabel}$ansiReset   '
        '$noteColor$ansiBold${pitch.centsLabel}$ansiReset   '
        '${_tuningBadge(pitch)}$heldTag',
      );
    } else {
      frame.boxCentered('${ansiGray}Play a note to tune...$ansiReset');
    }
    frame.boxLine();
  }

  static void _renderGauge(Frame frame, TunerViewState state) {
    final gaugeWidth = _odd(frame.innerWidth - 10);
    frame.boxCentered(_buildGaugePointerRow(state.pitch, gaugeWidth));
    frame.boxCentered(_buildGaugeTrackRow(state.pitch, gaugeWidth));
    frame.boxCentered(_buildGaugeLabelsRow(gaugeWidth));
    frame.boxLine();
  }

  static void _renderMeter(Frame frame, TunerViewState state) {
    final meterBar = formatLevelMeter(
      state.meter?.mono,
      barWidth: (frame.innerWidth - 32).clamp(16, 36),
    );
    final clarityLabel =
        '$ansiGray Clarity$ansiReset '
        '${state.clarityPercent.toString().padLeft(3)}%';
    frame.boxLine('$meterBar  $clarityLabel');

    if (state.errorMessage case final err?) {
      frame.boxLine(
        '$ansiRed$ansiBold! ${truncateText(err, frame.innerWidth - 2)}$ansiReset',
      );
    }
  }

  static void _renderFooter(Frame frame, TunerViewState state) {
    final settings = state.settings;
    final a4Color = settings.isDefaultA4 ? ansiGray : ansiYellow;
    frame.splitLine(
      '${a4Color}A4 ${settings.a4Label}$ansiReset  $ansiGray·  '
          'Gate ${settings.gateLabel}  ·  ${settings.accidentalSymbol}  ·  '
          '${settings.mode.shortLabel}$ansiReset',
      '$ansiCyan[m]$ansiReset ${ansiGray}Mode$ansiReset   '
          '$ansiCyan[s]$ansiReset ${ansiGray}Settings$ansiReset',
    );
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

  static int _needleIndex(SmoothedPitch pitch, int gaugeWidth) {
    final clamped = pitch.cents.clamp(-50.0, 50.0);
    return ((clamped + 50.0) / 100.0 * (gaugeWidth - 1)).round().clamp(
      0,
      gaugeWidth - 1,
    );
  }

  static String _buildGaugePointerRow(SmoothedPitch? pitch, int gaugeWidth) {
    final center = gaugeWidth ~/ 2;
    if (pitch == null) {
      return '${' ' * center}$ansiGray▽$ansiReset${' ' * center}';
    }

    final pos = _needleIndex(pitch, gaugeWidth);
    final color = _noteColor(pitch);
    return '${' ' * pos}$color$ansiBold▼$ansiReset${' ' * (gaugeWidth - 1 - pos)}';
  }

  static String _buildGaugeTrackRow(SmoothedPitch? pitch, int gaugeWidth) {
    final center = gaugeWidth ~/ 2;
    final quarter = gaugeWidth ~/ 4;
    final inTune = pitch != null && pitch.isLive && pitch.isInTune;
    final needlePos = pitch == null ? -1 : _needleIndex(pitch, gaugeWidth);
    final needleColor = _noteColor(pitch);
    final centerColor = inTune ? ansiGreen : ansiWhite;

    String glyph(int i) {
      if (i == needlePos) return '$needleColor$ansiBold●$ansiReset';
      if (i == center) return '$centerColor$ansiBold┃$ansiReset';
      if ((i - center).abs() == 1) {
        return inTune ? '$ansiGreen═$ansiReset' : '$ansiGray─$ansiReset';
      }
      if (i == 0 ||
          i == gaugeWidth - 1 ||
          i == quarter ||
          i == gaugeWidth - 1 - quarter) {
        return '$ansiGray┼$ansiReset';
      }
      return '$ansiGray─$ansiReset';
    }

    final buf = StringBuffer();
    for (int i = 0; i < gaugeWidth; i++) {
      buf.write(glyph(i));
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
