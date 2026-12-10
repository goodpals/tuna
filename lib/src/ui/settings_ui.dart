import 'package:hum/hum.dart';

import '../settings/tuner_settings.dart';
import 'ansi.dart';
import 'frame.dart';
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
  required final int channelCount,
  required final TunerSettings settings,
  required final SettingsItem selected,
  required final MeterReading? meter,
}) {
  /// Formatted channel label (e.g. `'Ch 1 / 4'`).
  String get channelLabel => 'Ch ${settings.channel + 1} / $channelCount';
}

/// Renders the interactive tuner settings menu into an ANSI string buffer.
class const SettingsUi() {
  /// Formats a complete settings frame ready to write directly to `stdout`.
  String render(SettingsViewState state, {int terminalWidth = 72}) {
    final frame = Frame(terminalWidth: terminalWidth);
    final settings = state.settings;

    // 1. Header
    frame.splitLine(
      '$ansiBold$ansiCyan♫ TUNA$ansiReset  $ansiGray─  Settings$ansiReset',
      '$ansiGray[Esc] Back   [q] Quit$ansiReset',
    );
    frame.topBorder();
    frame.boxLine();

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
      frame.boxLine(' $prefix $labelStr $valueStr$hintStr');
    }

    // 2. Settings rows
    final maxDeviceLen = (frame.innerWidth - 34).clamp(12, 36);
    settingRow(
      item: SettingsItem.device,
      label: 'Input Device',
      value: truncateText(state.deviceName, maxDeviceLen),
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

    settingRow(
      item: SettingsItem.a4,
      label: 'Reference A4',
      value: '◀ ${settings.a4.toStringAsFixed(0)} Hz ▶',
      hint: settings.isDefaultA4 ? null : '[r] reset',
    );

    settingRow(
      item: SettingsItem.gate,
      label: 'Noise Gate',
      value: '◀ ${settings.gateDb.toStringAsFixed(0)} dB ▶',
    );

    settingRow(
      item: SettingsItem.accidentals,
      label: 'Accidentals',
      value: settings.useSharps ? '◀ Sharps (#) ▶' : '◀ Flats (b) ▶',
    );

    frame.boxLine();

    // 3. Divider + live input meter so Channel and Gate can be dialed in live
    frame.divider();
    final mono = state.meter?.mono;
    final gateOpen = mono != null && mono.rmsDb >= settings.gateDb;
    final gateBadge = gateOpen
        ? '$ansiGreen${ansiBold}OPEN $ansiReset'
        : '${ansiGray}GATED$ansiReset';
    final meterBar = formatLevelMeter(
      mono,
      barWidth: (frame.innerWidth - 28).clamp(16, 36),
    );
    frame.boxLine('$meterBar   $gateBadge');

    frame.bottomBorder();

    // 4. Footer
    frame.line(
      ' $ansiGray$ansiCyan[↑/↓]$ansiReset Move  '
      '$ansiCyan[←/→]$ansiReset Adjust  '
      '$ansiCyan[Enter]$ansiReset Select  '
      '$ansiCyan[Esc/s]$ansiReset Back',
    );

    return frame.build();
  }
}
