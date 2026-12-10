import 'dart:async';

import 'keys.dart';

/// Contract for an interactive terminal screen that renders frames and handles
/// decoded [KeyEvent]s.
abstract interface class Screen {
  /// Renders the screen for the given [terminalWidth] in columns.
  String render(int terminalWidth);

  /// Handles a decoded keyboard event.
  FutureOr<void> onKey(KeyEvent key);
}

/// Simple navigation stack of [Screen]s with push/pop/replace operations.
class ScreenStack({required Screen initial}) {
  final List<Screen> _stack = [initial];

  /// The currently active (topmost) screen.
  Screen get current => _stack.last;

  /// Number of screens currently on the stack.
  int get length => _stack.length;

  /// Pushes [screen] on top of the stack, making it active.
  void push(Screen screen) => _stack.add(screen);

  /// Pops the topmost screen if more than one screen is on the stack.
  void pop() {
    if (_stack.length > 1) {
      _stack.removeLast();
    }
  }

  /// Replaces the topmost screen with [screen].
  void replace(Screen screen) {
    _stack[_stack.length - 1] = screen;
  }
}
