import 'dart:async';

import '../ui/keys.dart';
import '../ui/screen.dart';
import '../ui/settings_ui.dart';

/// Interactive settings screen owning row selection state and delegating
/// rendering to [SettingsUi].
class SettingsScreen({
  required final SettingsViewState Function(SettingsItem selected) buildState,
  required final bool canSwitchDevice,
  required final FutureOr<void> Function(int delta) onAdjustChannel,
  required final FutureOr<void> Function(double delta) onAdjustA4,
  required final FutureOr<void> Function() onResetA4,
  required final FutureOr<void> Function(double deltaDb) onAdjustGate,
  required final FutureOr<void> Function() onToggleAccidentals,
  required final void Function() onSwitchDevice,
  required final void Function() onBack,
  required final void Function() onQuit,
  final SettingsUi ui = const SettingsUi(),
}) implements Screen {
  SettingsItem _selected = .device;

  /// Currently highlighted settings row.
  SettingsItem get selected => _selected;

  @override
  String render(int terminalWidth) =>
      ui.render(buildState(_selected), terminalWidth: terminalWidth);

  @override
  Future<void> onKey(KeyEvent key) async {
    const items = SettingsItem.values;

    switch (key) {
      case CharKey(char: 'q' || 'Q'):
        onQuit();
      case EscapeKey() || CharKey(char: 's' || 'S'):
        onBack();
      case ArrowUpKey() || CharKey(char: 'k' || 'K'):
        _selected = items[(_selected.index - 1 + items.length) % items.length];
      case ArrowDownKey() || CharKey(char: 'j' || 'J'):
        _selected = items[(_selected.index + 1) % items.length];
      case ArrowLeftKey() || CharKey(char: 'h' || 'H' || '-'):
        if (_selected != .device) {
          await _adjust(-1);
        }
      case ArrowRightKey() || CharKey(char: 'l' || 'L' || '+' || '='):
        if (_selected != .device) {
          await _adjust(1);
        }
      case EnterKey() || SpaceKey():
        await _adjust(1);
      case CharKey(char: 'r' || 'R') when _selected == .a4:
        await onResetA4();
      default:
        break;
    }
  }

  Future<void> _adjust(int delta) async {
    switch (_selected) {
      case .device:
        if (canSwitchDevice) onSwitchDevice();
      case .channel:
        await onAdjustChannel(delta);
      case .a4:
        await onAdjustA4(delta.toDouble());
      case .gate:
        await onAdjustGate(delta * 3.0);
      case .accidentals:
        await onToggleAccidentals();
    }
  }
}
