import 'dart:async';
import 'dart:convert';
import 'dart:io' show stdout;

import 'package:hum_cpal/hum_cpal.dart';

import 'ansi.dart';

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
    final buf = StringBuffer()..write(ansiCursorHome);

    void line(String text) => buf.writeln('$text$ansiClearToEndOfLine');

    line(
      ' $ansiBold$ansiCyan♫ TUNA$ansiReset  $ansiGray─  Select Audio Input Device$ansiReset',
    );
    line(' ${'─' * 64}');
    line('');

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
        line(
          ' $ansiCyan$ansiBold▸ ${i + 1}. ${d.name}$ansiReset$defaultTag $meta',
        );
      } else {
        line('   $ansiGray${i + 1}.$ansiReset ${d.name}$defaultTag $meta');
      }
    }

    line('');
    line(' ${'─' * 64}');
    line(
      ' $ansiGray[↑/↓] or [j/k] Move   [1-${devices.length}] Quick pick   '
      '[Enter] Select   [q] Quit$ansiReset',
    );
    buf.write(ansiClearToEndOfScreen);
    stdout.write(buf.toString());
  }

  final completer = Completer<CpalDeviceInfo?>();

  render();

  final sub = input.listen((bytes) {
    if (completer.isCompleted) return;
    final text = utf8.decode(bytes, allowMalformed: true);

    if (text == 'q' || text == 'Q' || text == '\x03' || text == '\x1b') {
      completer.complete(null);
      return;
    }

    if (text == '\r' || text == '\n') {
      completer.complete(devices[selected]);
      return;
    }

    if (text.contains('\x1b[A') || text == 'k' || text == 'K') {
      selected = (selected - 1 + devices.length) % devices.length;
      render();
      return;
    }

    if (text.contains('\x1b[B') || text == 'j' || text == 'J') {
      selected = (selected + 1) % devices.length;
      render();
      return;
    }

    // Direct 1-9 number selection.
    if (text.length == 1) {
      final digit = int.tryParse(text);
      if (digit != null && digit >= 1 && digit <= devices.length) {
        completer.complete(devices[digit - 1]);
      }
    }
  });

  try {
    return await completer.future;
  } finally {
    await sub.cancel();
  }
}
