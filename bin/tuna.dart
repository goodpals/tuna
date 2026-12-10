import 'dart:io' show exitCode;

import 'package:tuna/tuna.dart';

Future<void> main(List<String> arguments) async {
  exitCode = await runCli(arguments);
}
