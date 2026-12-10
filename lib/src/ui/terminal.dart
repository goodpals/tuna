import 'dart:async';
import 'dart:io' show StdinException, stdin, stdout;

import 'ansi.dart';

/// Manages raw terminal mode, the alternate screen buffer, and a shared
/// broadcast input stream over `stdin`.
///
/// In `dart:io`, cancelling a subscription directly on `stdin` closes the
/// underlying file descriptor. Keeping a single subscription inside
/// [TerminalSession] allows multiple UI screens (e.g. device picker -> tuner)
/// to subscribe and unsubscribe cleanly without breaking `stdin`.
class TerminalSession._({
  required final bool _oldLineMode,
  required final bool _oldEchoMode,
}) {
  this {
    _stdinSub = stdin.listen(_inputController.add);
  }

  final StreamController<List<int>> _inputController =
      StreamController<List<int>>.broadcast();
  late final StreamSubscription<List<int>> _stdinSub;
  bool _disposed = false;

  /// Broadcast stream of raw byte chunks read from `stdin`.
  Stream<List<int>> get input => _inputController.stream;

  /// Current terminal width in columns (falls back to [fallback] when not
  /// attached to a TTY).
  int columns({int fallback = 72}) =>
      stdout.hasTerminal ? stdout.terminalColumns : fallback;

  /// Whether both `stdin` and `stdout` are attached to an interactive TTY
  /// that supports raw terminal mode.
  static bool get isInteractive {
    if (!stdin.hasTerminal || !stdout.hasTerminal) return false;
    try {
      stdin.lineMode;
      return true;
    } on StdinException {
      return false;
    }
  }

  /// Enters raw mode, switches to the alternate screen buffer, and hides the
  /// cursor.
  static TerminalSession enter() {
    if (!isInteractive) {
      throw StateError('tuna requires an interactive terminal (TTY).');
    }

    final oldLineMode = stdin.lineMode;
    final oldEchoMode = stdin.echoMode;
    stdin.lineMode = false;
    stdin.echoMode = false;
    stdout.write('$ansiAltScreenEnter$ansiCursorHide');

    return TerminalSession._(
      oldLineMode: oldLineMode,
      oldEchoMode: oldEchoMode,
    );
  }

  /// Restores terminal modes and exits the alternate screen buffer.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;

    // Restore line/echo modes BEFORE cancelling the stdin subscription,
    // because cancelling stdin closes its file descriptor in dart:io.
    stdin.lineMode = _oldLineMode;
    stdin.echoMode = _oldEchoMode;
    stdout.write('$ansiCursorShow$ansiAltScreenExit');

    await _stdinSub.cancel();
    await _inputController.close();
  }
}
