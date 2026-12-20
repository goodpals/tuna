import 'dart:async';

import '../settings/tuner_mode.dart';
import '../ui/keys.dart';
import '../ui/mode_ui.dart';
import '../ui/screen.dart';

/// Interactive mode picker owning row selection state and delegating
/// rendering to [ModeUi].
class ModeScreen({
  required final TunerMode Function() activeMode,
  required final FutureOr<void> Function(TunerMode mode) onSelectMode,
  required final void Function() onBack,
  required final void Function() onQuit,
  final ModeUi ui = const ModeUi(),
}) implements Screen {
  late TunerMode _selected = activeMode();

  /// Currently highlighted mode row.
  TunerMode get selected => _selected;

  @override
  String render(int terminalWidth) => ui.render(
    ModeViewState(active: activeMode(), selected: _selected),
    terminalWidth: terminalWidth,
  );

  @override
  Future<void> onKey(KeyEvent key) async {
    const modes = TunerMode.values;

    switch (key) {
      case CharKey(char: 'q' || 'Q'):
        onQuit();
      case EscapeKey() || CharKey(char: 'm' || 'M'):
        onBack();
      case ArrowUpKey() || CharKey(char: 'k' || 'K'):
        _selected = modes[(_selected.index - 1 + modes.length) % modes.length];
      case ArrowDownKey() || CharKey(char: 'j' || 'J'):
        _selected = modes[(_selected.index + 1) % modes.length];
      case EnterKey() || SpaceKey():
        await onSelectMode(_selected);
        onBack();
      default:
        break;
    }
  }
}
