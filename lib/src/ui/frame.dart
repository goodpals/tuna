import 'ansi.dart';

/// Flicker-free ANSI frame builder with box-drawing borders and alignment
/// helpers shared across TUI screens.
class Frame({
  int terminalWidth = 72,
  int minWidth = 60,
  int maxWidth = 76,
}) {
  /// Clamped total frame width in columns.
  final int width = terminalWidth.clamp(minWidth, maxWidth);

  /// Usable content width inside ` │ <content> │`.
  int get innerWidth => width - 4;

  final StringBuffer _buf = StringBuffer()..write(ansiCursorHome);

  /// Appends a single line cleared to the end of the terminal row.
  void line([String text = '']) => _buf.writeln('$text$ansiClearToEndOfLine');

  /// Appends a left/right split row aligned to the outer frame width.
  void splitLine(String left, String right) {
    final gap = (width - 2) - visibleLength(left) - visibleLength(right);
    line(' $left${' ' * (gap > 1 ? gap : 1)}$right');
  }

  /// Appends the top box border (`┌───┐`).
  void topBorder() => line(' $ansiGray┌${'─' * (width - 2)}┐$ansiReset');

  /// Appends an interior horizontal divider (`├───┤`).
  void divider() => line(' $ansiGray├${'─' * (width - 2)}┤$ansiReset');

  /// Appends the bottom box border (`└───┘`).
  void bottomBorder() => line(' $ansiGray└${'─' * (width - 2)}┘$ansiReset');

  /// Appends a line framed inside `│ ... │`, right-padded to [innerWidth].
  void boxLine([String content = '']) {
    final pad = innerWidth - visibleLength(content);
    final rightPad = pad > 0 ? ' ' * pad : '';
    line(' $ansiGray│$ansiReset $content$rightPad $ansiGray│$ansiReset');
  }

  /// Appends a centered line framed inside `│ ... │`.
  void boxCentered(String content) =>
      boxLine(centerAnsi(content, innerWidth));

  /// Finalizes the frame, clearing any leftover rows below it.
  String build() {
    _buf.write(ansiClearToEndOfScreen);
    return _buf.toString();
  }
}
