import 'package:hum/hum.dart';

import 'ansi.dart';
import 'level_meter.dart';

/// Selectable rows in the interactive settings menu.
enum SettingsItem {
  device,
  channel,
  a4,
  gate,
  accidentals,
}

/// Snapshot of everything needed to render one frame of the settings screen.
class const SettingsViewState({
  required final String deviceName,
  required final int sampleRate,
  required final bool canSwitchDevice,
  required final int channel,
  required final int channelCount,
  required final double a4,
  required final double gateDb,
  required final bool useSharps,
  required final SettingsItem selected,
  required final MeterReading? meter,
}) {
  /// Formatted channel label (e.g. `'Ch 1 / 4'`).
  String get channelLabel => 'Ch ${channel + 1} / $channelCount';
}

/// Renders the interactive tuner settings menu into an ANSI string buffer.
class SettingsUi {
  static const int _minWidth = 60;
  static const int _maxWidth = 76;

  /// Formats a complete settings frame ready to write directly to `stdout`.
  String render(SettingsViewState state, {int terminalWidth = 72}) {
    final width = terminalWidth.clamp(_minWidth, _maxWidth);
    final innerWidth = width - 4; // ' │ ' + content + ' │'

    final buf = StringBuffer()..write(ansiCursorHome);

    void line(String text) => buf.writeln('$text$ansiClearToEndOfLine');

    void boxLine(String content) {
      final pad = innerWidth - visibleLength(content);
      final rightPad = pad > 0 ? ' ' * pad : '';
      line(' $ansiGray│$ansiReset $content$rightPad $ansiGray│$ansiReset');
    }

    // 1. Header
    final headerLeft =
        '$ansiBold$ansiCyan♫ TUNA$ansiReset  $ansiGray─  Settings$ansiReset';
    final headerRight = '$ansiGray[Esc] Back   [q] Quit$ansiReset';
    final headerGap = (width - 2) -
        visibleLength(headerLeft) -
        visibleLength(headerRight);
    line(' $headerLeft${' ' * (headerGap > 1 ? headerGap : 1)}$headerRight');
    line(' $ansiGray┌${'─' * (width - 2)}┐$ansiReset');

    boxLine('');

    void settingRow({
      required SettingsItem item,
      required String label,
      required String value,
      String? hint,
    }) {
      final isSel = state.selected == item;
      final prefix = isSel ? '$ansiCyan$ansiBold▸$ansiReset' : ' ';
      final labelStr = isSel
          ? '$ansiWhite$ansiBold${label.padRight(16)}$ansiReset'
          : '$ansiGray${label.padRight(16)}$ansiReset';
      final valueStr = isSel ? '$ansiCyan$ansiBold$value$ansiReset' : value;
      final hintStr = hint != null ? '  $ansiGray$hint$ansiReset' : '';
      boxLine(' $prefix $labelStr $valueStr$hintStr');
    }

    // 2. Settings rows
    final maxDeviceLen = (innerWidth - 34).clamp(12, 36);
    settingRow(
      item: SettingsItem.device,
      label: 'Input Device',
      value: _truncate(state.deviceName, maxDeviceLen),
      hint: state.canSwitchDevice ? '[Enter] change' : '(only device)',
    );

    settingRow(
      item: SettingsItem.channel,
      label: 'Input Channel',
      value: state.channelCount > 1
          ? '◀ ${state.channelLabel} ▶'
          : state.channelLabel,
      hint: state.channelCount > 1 ? null : '(mono)',
    );

    final a4IsDefault = (state.a4 - 440.0).abs() < 0.05;
    settingRow(
      item: SettingsItem.a4,
      label: 'Reference A4',
      value: '◀ ${state.a4.toStringAsFixed(0)} Hz ▶',
      hint: a4IsDefault ? null : '[r] reset',
    );

    settingRow(
      item: SettingsItem.gate,
      label: 'Noise Gate',
      value: '◀ ${state.gateDb.toStringAsFixed(0)} dB ▶',
    );

    settingRow(
      item: SettingsItem.accidentals,
      label: 'Accidentals',
      value: state.useSharps ? '◀ Sharps (#) ▶' : '◀ Flats (b) ▶',
    );

    boxLine('');

    // 3. Divider + live input meter so Channel and Gate can be dialed in live
    line(' $ansiGray├${'─' * (width - 2)}┤$ansiReset');

    final mono = state.meter?.mono;
    final gateOpen = mono != null && mono.rmsDb >= state.gateDb;
    final gateBadge = gateOpen
        ? '$ansiGreen${ansiBold}OPEN $ansiReset'
        : '${ansiGray}GATED$ansiReset';
    final meterBar = formatLevelMeter(
      mono,
      barWidth: (innerWidth - 28).clamp(16, 36),
    );
    boxLine('$meterBar   $gateBadge');

    line(' $ansiGray└${'─' * (width - 2)}┘$ansiReset');

    // 4. Footer
    line(
      ' $ansiGray$ansiCyan[↑/↓]$ansiReset Move  '
      '$ansiCyan[←/→]$ansiReset Adjust  '
      '$ansiCyan[Enter]$ansiReset Select  '
      '$ansiCyan[Esc/s]$ansiReset Back',
    );

    buf.write(ansiClearToEndOfScreen);
    return buf.toString();
  }

  static String _truncate(String text, int maxLen) {
    if (maxLen <= 1) return '';
    if (text.length <= maxLen) return text;
    return '${text.substring(0, maxLen - 1)}…';
  }
}
