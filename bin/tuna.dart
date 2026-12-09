import 'dart:async';
import 'dart:convert';
import 'dart:io' show ProcessSignal, exit, exitCode, stderr, stdout;

import 'package:hum/hum.dart';
import 'package:tuna/tuna.dart';

Future<void> main() async {
  final devices = TunerEngine.probeInputDevices();
  if (devices.isEmpty) {
    stderr.writeln('No audio input devices found.');
    exitCode = 1;
    return;
  }

  final terminal = TerminalSession.enter();
  TunerEngine? engine;
  String? startupError;

  try {
    final device = await pickInputDevice(devices, input: terminal.input);
    if (device == null) {
      return;
    }

    try {
      engine = await TunerEngine.start(device: device);
    } catch (e) {
      startupError = 'Failed to start audio capture on "${device.name}": $e';
      exitCode = 1;
      return;
    }

    final activeEngine = engine;
    final smoother = PitchSmoother();
    final ui = TunerUi();

    MeterReading? latestMeter;
    String? errorMessage;
    bool useSharps = true;

    final pitchSub = activeEngine.pitchReadings.listen(smoother.add);
    final meterSub = activeEngine.meterReadings.listen((r) => latestMeter = r);
    final errorSub = activeEngine.errors.listen(
      (e) => errorMessage = '${e.error}',
    );

    void render() {
      final state = TunerViewState(
        deviceName: activeEngine.device.name,
        sampleRate: activeEngine.inputConfig.sampleRate,
        channel: activeEngine.channel,
        channelCount: activeEngine.channelCount,
        a4: activeEngine.a4,
        gateDb: activeEngine.gateDb,
        useSharps: useSharps,
        pitch: smoother.current(),
        rawClarity: smoother.rawClarity,
        meter: latestMeter,
        errorMessage: errorMessage,
      );
      stdout.write(ui.render(state, terminalWidth: terminal.columns()));
    }

    final completer = Completer<void>();

    void quit() {
      if (!completer.isCompleted) completer.complete();
    }

    Future<void> handleInput(List<int> bytes) async {
      if (completer.isCompleted) return;
      final text = utf8.decode(bytes, allowMalformed: true);

      if (text.contains('q') || text.contains('Q') || text.contains('\x03')) {
        quit();
        return;
      }

      if (text.contains('b') || text.contains('B')) {
        useSharps = !useSharps;
        render();
        return;
      }

      if (text.contains('a')) {
        activeEngine.setA4(activeEngine.a4 - 1.0);
        render();
        return;
      }

      if (text.contains('A')) {
        activeEngine.setA4(activeEngine.a4 + 1.0);
        render();
        return;
      }

      if (text.contains('g')) {
        await activeEngine.setGateDb(activeEngine.gateDb - 3.0);
        render();
        return;
      }

      if (text.contains('G')) {
        await activeEngine.setGateDb(activeEngine.gateDb + 3.0);
        render();
        return;
      }

      if ((text.contains('c') || text.contains('C')) &&
          activeEngine.channelCount > 1) {
        smoother.reset();
        await activeEngine.nextChannel();
        render();
      }
    }

    render();

    final inputSub = terminal.input.listen(handleInput);
    final sigintSub = ProcessSignal.sigint.watch().listen((_) => quit());
    final sigwinchSub = ProcessSignal.sigwinch.watch().listen((_) => render());
    final renderTimer = Timer.periodic(
      const Duration(milliseconds: 33),
      (_) => render(),
    );

    try {
      await completer.future;
    } finally {
      renderTimer.cancel();
      await sigwinchSub.cancel();
      await sigintSub.cancel();
      await inputSub.cancel();
      await errorSub.cancel();
      await meterSub.cancel();
      await pitchSub.cancel();
    }
  } finally {
    await engine?.dispose();
    await terminal.dispose();
  }

  if (startupError != null) {
    stderr.writeln(startupError);
  }
  exit(exitCode);
}
