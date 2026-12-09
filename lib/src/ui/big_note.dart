/// 5-row Unicode block-art glyphs for large note readouts.
/// Beware the absolute units in this file, oh lawd they comin and so on.
library;

const int bigNoteHeight = 5;

const Map<String, List<String>> _glyphs = {
  'A': [
    ' ▄▀▀▄ ',
    '█    █',
    '█▄▄▄▄█',
    '█    █',
    '█    █',
  ],
  'B': [
    '█▀▀▀▄ ',
    '█    █',
    '█▀▀▀▄ ',
    '█    █',
    '█▄▄▄▀ ',
  ],
  'C': [
    ' ▄▀▀▀▄',
    '█     ',
    '█     ',
    '█     ',
    ' ▀▄▄▄▀',
  ],
  'D': [
    '█▀▀▀▄ ',
    '█    █',
    '█    █',
    '█    █',
    '█▄▄▄▀ ',
  ],
  'E': [
    '█▀▀▀▀▀',
    '█     ',
    '█▀▀▀▀ ',
    '█     ',
    '█▄▄▄▄▄',
  ],
  'F': [
    '█▀▀▀▀▀',
    '█     ',
    '█▀▀▀▀ ',
    '█     ',
    '█     ',
  ],
  'G': [
    ' ▄▀▀▀▄',
    '█     ',
    '█  ▀▀█',
    '█    █',
    ' ▀▄▄▄▀',
  ],
  '#': [
    ' █ █ ',
    '█████',
    ' █ █ ',
    '█████',
    ' █ █ ',
  ],
  'b': [
    '█    ',
    '█    ',
    '█▀▀▄ ',
    '█   █',
    '█▄▄▀ ',
  ],
  '-': [
    '      ',
    '      ',
    ' ▀▀▀▀ ',
    '      ',
    '      ',
  ],
  '0': [
    ' ▄▀▀▄ ',
    '█   ██',
    '█  █ █',
    '██   █',
    ' ▀▄▄▀ ',
  ],
  '1': [
    '  ▄█  ',
    ' ▀ █  ',
    '   █  ',
    '   █  ',
    ' ▄▄█▄▄',
  ],
  '2': [
    ' ▄▀▀▄ ',
    '█    █',
    '  ▄▄▀ ',
    '▄▀    ',
    '█▄▄▄▄█',
  ],
  '3': [
    ' ▄▀▀▄ ',
    '     █',
    '  ▀▀▄ ',
    '     █',
    ' ▀▄▄▀ ',
  ],
  '4': [
    '█   █ ',
    '█   █ ',
    '▀▀▀▀█▀',
    '    █ ',
    '    █ ',
  ],
  '5': [
    '█▀▀▀▀▀',
    '█▄▄▄  ',
    '    ▀▄',
    '     █',
    '▀▄▄▄▀ ',
  ],
  '6': [
    ' ▄▀▀▀ ',
    '█     ',
    '█▀▀▀▄ ',
    '█    █',
    ' ▀▄▄▀ ',
  ],
  '7': [
    '▀▀▀▀▀█',
    '    ▄▀',
    '   █  ',
    '  █   ',
    '  █   ',
  ],
  '8': [
    ' ▄▀▀▄ ',
    '█    █',
    ' ▄▀▀▄ ',
    '█    █',
    ' ▀▄▄▀ ',
  ],
  '9': [
    ' ▄▀▀▄ ',
    '█    █',
    ' ▀▄▄▄█',
    '     █',
    ' ▄▄▄▀ ',
  ],
  ' ': [
    '  ',
    '  ',
    '  ',
    '  ',
    '  ',
  ],
};

/// Renders [text] (e.g. `'E2'`, `'F#3'`, `'Bb2'`, `'--'`) into [bigNoteHeight]
/// horizontal rows of block characters.
List<String> renderBigNote(String text) {
  final rows = List.generate(bigNoteHeight, (_) => StringBuffer());
  final chars = text.split('');

  for (int i = 0; i < chars.length; i++) {
    final glyph = _glyphs[chars[i]] ?? _glyphs[' ']!;
    for (int r = 0; r < bigNoteHeight; r++) {
      if (i > 0) rows[r].write(' ');
      rows[r].write(glyph[r]);
    }
  }

  return [for (final row in rows) row.toString()];
}
