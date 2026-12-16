import '../settings/tuner_mode.dart';
import 'ansi.dart';
import 'frame.dart';

/// Snapshot of everything needed to render one frame of the mode screen.
class const ModeViewState({
  required final TunerMode active,
  required final TunerMode selected,
});

/// Renders the instrument mode picker into an ANSI string buffer.
class const ModeUi() {
  /// Formats a complete mode frame ready to write directly to `stdout`.
  String render(ModeViewState state, {int terminalWidth = 72}) {
    final frame = Frame(terminalWidth: terminalWidth);

    frame.splitLine(
      '$ansiBold$ansiCyan♫ TUNA$ansiReset  $ansiGray─  Mode$ansiReset',
      '$ansiGray[Esc] Back   [q] Quit$ansiReset',
    );
    frame.topBorder();
    frame.boxLine();

    for (final mode in TunerMode.values) {
      final isSel = state.selected == mode;
      final isActive = state.active == mode;
      final prefix = isSel ? '$ansiCyan$ansiBold▸$ansiReset' : ' ';
      final marker = isActive ? '●' : '○';
      final label = '$marker ${mode.label}';
      final labelStr = isSel
          ? '$ansiCyan$ansiBold$label$ansiReset'
          : '$ansiGray$label$ansiReset';
      frame.boxLine(' $prefix $labelStr');
      frame.boxLine(
        '     $ansiGray${truncateText(mode.description, frame.innerWidth - 6)}'
        '$ansiReset',
      );
      frame.boxLine();
    }

    frame.bottomBorder();

    frame.line(
      ' $ansiGray$ansiCyan[↑/↓]$ansiReset Move  '
      '$ansiCyan[Enter]$ansiReset Select  '
      '$ansiCyan[Esc/m]$ansiReset Back',
    );

    return frame.build();
  }
}
