/// ANSI escape sequence constants and small terminal helpers.
library;

/// Resets all SGR attributes.
const String ansiReset = '\x1b[0m';

/// Bold text attribute.
const String ansiBold = '\x1b[1m';

/// Dim text attribute.
const String ansiDim = '\x1b[2m';

/// Foreground colors.
const String ansiGray = '\x1b[90m';
const String ansiRed = '\x1b[91m';
const String ansiGreen = '\x1b[92m';
const String ansiYellow = '\x1b[93m';
const String ansiBlue = '\x1b[94m';
const String ansiMagenta = '\x1b[95m';
const String ansiCyan = '\x1b[96m';
const String ansiWhite = '\x1b[97m';

/// Screen & cursor control sequences.
const String ansiAltScreenEnter = '\x1b[?1049h';
const String ansiAltScreenExit = '\x1b[?1049l';
const String ansiCursorHide = '\x1b[?25l';
const String ansiCursorShow = '\x1b[?25h';
const String ansiCursorHome = '\x1b[H';
const String ansiClearToEndOfLine = '\x1b[K';
const String ansiClearToEndOfScreen = '\x1b[J';

final RegExp _ansiPattern = RegExp(r'\x1b\[[0-9;]*[a-zA-Z]');

/// Returns the visible character length of [text] ignoring ANSI SGR escapes.
int visibleLength(String text) => text.replaceAll(_ansiPattern, '').length;

/// Centers [text] within [width] columns using its visible (ANSI-stripped)
/// length.
String centerAnsi(String text, int width) {
  final pad = width - visibleLength(text);
  if (pad <= 0) return text;
  final left = pad ~/ 2;
  return '${' ' * left}$text';
}

/// Truncates plain [text] to at most [maxLength] characters, appending an
/// ellipsis (`…`) when truncated.
String truncateText(String text, int maxLength) {
  if (maxLength <= 1) return '';
  if (text.length <= maxLength) return text;
  return '${text.substring(0, maxLength - 1)}…';
}
