import 'dart:io' show exit;

import 'package:tuna/tuna.dart';

Future<void> main() async {
  exit(await TunerApp().run());
}
