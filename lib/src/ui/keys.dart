import 'dart:convert';

/// Decoded terminal keyboard input event.
sealed class const KeyEvent();

/// Up arrow key (`ESC [ A`).
final class const ArrowUpKey() extends KeyEvent;

/// Down arrow key (`ESC [ B`).
final class const ArrowDownKey() extends KeyEvent;

/// Right arrow key (`ESC [ C`).
final class const ArrowRightKey() extends KeyEvent;

/// Left arrow key (`ESC [ D`).
final class const ArrowLeftKey() extends KeyEvent;

/// Enter / Return key (`\r` or `\n`).
final class const EnterKey() extends KeyEvent;

/// Bare Escape key (`0x1b`).
final class const EscapeKey() extends KeyEvent;

/// Control-C interrupt byte (`0x03`).
final class const CtrlCKey() extends KeyEvent;

/// Space bar (`' '`).
final class const SpaceKey() extends KeyEvent;

/// A printable character key.
final class const CharKey(final String char) extends KeyEvent;

/// Parses a raw byte chunk from `stdin` into a [KeyEvent], or `null` if the
/// sequence is unrecognized.
KeyEvent? parseKey(List<int> bytes) {
  if (bytes.isEmpty) return null;
  final text = utf8.decode(bytes, allowMalformed: true);

  if (text == '\x03') return const CtrlCKey();
  if (text == '\x1b') return const EscapeKey();
  if (text == '\r' || text == '\n') return const EnterKey();
  if (text == ' ') return const SpaceKey();

  if (text.contains('\x1b[A')) return const ArrowUpKey();
  if (text.contains('\x1b[B')) return const ArrowDownKey();
  if (text.contains('\x1b[C')) return const ArrowRightKey();
  if (text.contains('\x1b[D')) return const ArrowLeftKey();

  if (text.length == 1) return CharKey(text);
  return null;
}
