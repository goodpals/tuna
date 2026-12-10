import 'dart:io' show stderr, stdout;

import 'package:args/args.dart';

import 'tuner_app.dart';

/// Current `tuna` CLI version (keep in sync with `pubspec.yaml`).
const String tunaVersion = '0.1.0';

/// Builds the top-level CLI argument parser for `tuna`.
ArgParser buildArgParser() => ArgParser()
  ..addFlag(
    'help',
    abbr: 'h',
    negatable: false,
    help: 'Print usage information.',
  )
  ..addFlag(
    'version',
    abbr: 'v',
    negatable: false,
    help: 'Print the tuna version.',
  );

/// Parses [arguments], handles `--help` and `--version`, and launches
/// [TunerApp] when invoked normally. Returns a POSIX exit code.
Future<int> runCli(
  List<String> arguments, {
  StringSink? out,
  StringSink? err,
  Future<int> Function()? runApp,
}) async {
  final outSink = out ?? stdout;
  final errSink = err ?? stderr;
  final parser = buildArgParser();

  final ArgResults results;
  try {
    results = parser.parse(arguments);
  } on FormatException catch (e) {
    errSink
      ..writeln(e.message)
      ..writeln()
      ..writeln(_usage(parser));
    return 64;
  }

  if (results.flag('help')) {
    outSink.writeln(_usage(parser));
    return 0;
  }

  if (results.flag('version')) {
    outSink.writeln('tuna $tunaVersion');
    return 0;
  }

  if (results.rest.isNotEmpty) {
    errSink
      ..writeln('Unexpected arguments: ${results.rest.join(' ')}')
      ..writeln()
      ..writeln(_usage(parser));
    return 64;
  }

  final launch = runApp ?? () => TunerApp().run();
  return launch();
}

String _usage(ArgParser parser) =>
    'tuna — interactive CLI guitar tuner\n'
    'Just run it without arguments to use it interactively'
    '\n'
    'Usage: tuna [options]\n'
    '\n'
    '${parser.usage}';
