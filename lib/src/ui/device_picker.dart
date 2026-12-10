import 'dart:async';
import 'dart:io' show stdout;

import 'package:hum_cpal/hum_cpal.dart';

import 'ansi.dart';
import 'frame.dart';
import 'keys.dart';

/// Prompts the user to pick an audio input device interactively when multiple
/// devices are available.
///
/// Expects the caller to manage raw mode and the alternate screen buffer (via
/// `TerminalSession`) and pass its broadcast [input] stream.
///
/// Returns `null` if the user cancels (presses `q`, `Esc`, or `Ctrl+C`).
Future<CpalDeviceInfo?> pickInputDevice(
  List<CpalDeviceInfo> devices, {
  required Stream<List<int>> input,
  String? initialDeviceId,
  int terminalWidth = 72,
}) async {
  if (devices.isEmpty) return null;
  if (devices.length == 1) return devices.first;

  // Start highlighted on the requested device, or fall back to system default.
  int selected = initialDeviceId != null
      ? devices.indexWhere((d) => d.id == initialDeviceId)
      : -1;
  if (selected < 0) {
    selected = devices.indexWhere((d) => d.isDefaultInput);
  }
  if (selected < 0) selected = 0;

  void render() {
    final frame = Frame(terminalWidth: terminalWidth);

    frame.splitLine(
      '$ansiBold$ansiCyan♫ TUNA$ansiReset  $ansiGray─  Select Audio Input Device$ansiReset',
      '$ansiGray[q] Quit$ansiReset',
    );
    frame.topBorder();
    frame.boxLine();

    for (int i = 0; i < devices.length; i++) {
      final d = devices[i];
      final cfg = d.defaultInput!;
      final isSel = i == selected;
      final defaultTag = d.isDefaultInput
          ? ' $ansiGreen[default]$ansiReset'
          : '';
      final chLabel = cfg.channels == 1 ? '1 ch' : '${cfg.channels} ch';
      final meta = '$ansiGray(${cfg.sampleRate} Hz, $chLabel)$ansiReset';

      if (isSel) {
        frame.boxLine(
          ' $ansiCyan$ansiBold▸ ${i + 1}. ${d.name}$ansiReset$defaultTag $meta',
        );
      } else {
        frame.boxLine(
          '   $ansiGray${i + 1}.$ansiReset ${d.name}$defaultTag $meta',
        );
      }
    }

    frame.boxLine();
    frame.bottomBorder();
    frame.line(
      ' $ansiGray$ansiCyan[↑/↓]$ansiReset Move  '
      '$ansiCyan[1-${devices.length}]$ansiReset Quick pick  '
      '$ansiCyan[Enter]$ansiReset Select  '
      '$ansiCyan[Esc/q]$ansiReset Cancel',
    );

    stdout.write(frame.build());
  }

  final completer = Completer<CpalDeviceInfo?>();
  render();

  final sub = input.listen((bytes) {
    if (completer.isCompleted) return;
    switch (parseKey(bytes)) {
      case CtrlCKey() || EscapeKey() || CharKey(char: 'q' || 'Q'):
        completer.complete(null);
      case EnterKey():
        completer.complete(devices[selected]);
      case ArrowUpKey() || CharKey(char: 'k' || 'K'):
        selected = (selected - 1 + devices.length) % devices.length;
        render();
      case ArrowDownKey() || CharKey(char: 'j' || 'J'):
        selected = (selected + 1) % devices.length;
        render();
      case CharKey(:final char):
        final digit = int.tryParse(char);
        if (digit != null && digit >= 1 && digit <= devices.length) {
          completer.complete(devices[digit - 1]);
        }
      default:
        break;
    }
  });

  try {
    return await completer.future;
  } finally {
    await sub.cancel();
  }
}
