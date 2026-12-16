import '../ui/keys.dart';
import '../ui/screen.dart';
import '../ui/tuner_ui.dart';

/// Main chromatic tuner screen delegating rendering to [TunerUi].
class TunerScreen({
  required final TunerViewState Function() buildState,
  required final void Function() onOpenSettings,
  required final void Function() onOpenMode,
  required final void Function() onQuit,
  final TunerUi ui = const TunerUi(),
}) implements Screen {
  @override
  String render(int terminalWidth) =>
      ui.render(buildState(), terminalWidth: terminalWidth);

  @override
  void onKey(KeyEvent key) {
    switch (key) {
      case CharKey(char: 'q' || 'Q'):
        onQuit();
      case CharKey(char: 's' || 'S'):
        onOpenSettings();
      case CharKey(char: 'm' || 'M'):
        onOpenMode();
      default:
        break;
    }
  }
}
