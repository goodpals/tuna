import 'dart:async';
import 'dart:convert';
import 'dart:io' show ProcessSignal, exit, exitCode, stderr, stdout;

import 'package:hum/hum.dart';
import 'package:hum_cpal/hum_cpal.dart';
import 'package:tuna/tuna.dart';

enum _Screen { tuner, settings }

enum _SessionExit { quit, switchDevice }

Future<void> main() async {
  List<CpalDeviceInfo> devices = TunerEngine.probeInputDevices();
  if (devices.isEmpty) {
    stderr.writeln('No audio input devices found.');
    exitCode = 1;
    return;
  }

  final terminal = TerminalSession.enter();
  String? startupError;

  double a4 = 440.0;
  double gateDb = -55.0;
  bool useSharps = true;
  CpalDeviceInfo? activeDevice;

  try {
    while (true) {
      final isSwitching = activeDevice != null;
      if (isSwitching) {
        devices = TunerEngine.probeInputDevices();
      }

      final picked = await pickInputDevice(
        devices,
        input: terminal.input,
        initialDeviceId: activeDevice?.id,
      );

      if (picked == null) {
        if (!isSwitching) break;
        // Cancelled device switch — resume previous device.
      } else {
        activeDevice = picked;
      }

      final device = activeDevice;
      final TunerEngine engine;
      try {
        engine = await TunerEngine.start(
          device: device,
          a4: a4,
          gateDb: gateDb,
        );
      } catch (e) {
        startupError = 'Failed to start audio capture on "${device.name}": $e';
        exitCode = 1;
        break;
      }

      final _SessionExit result;
      try {
        final session = await _runTunerSession(
          terminal: terminal,
          engine: engine,
          canSwitchDevice: devices.length > 1,
          initialUseSharps: useSharps,
        );
        result = session.exit;
        a4 = engine.a4;
        gateDb = engine.gateDb;
        useSharps = session.useSharps;
      } finally {
        await engine.dispose();
      }

      if (result == _SessionExit.quit) {
        break;
      }
    }
  } finally {
    await terminal.dispose();
  }

  if (startupError != null) {
    stderr.writeln(startupError);
  }
  exit(exitCode);
}

Future<({_SessionExit exit, bool useSharps})> _runTunerSession({
  required TerminalSession terminal,
  required TunerEngine engine,
  required bool canSwitchDevice,
  required bool initialUseSharps,
}) async {
  final smoother = PitchSmoother();
  final tunerUi = TunerUi();
  final settingsUi = SettingsUi();

  MeterReading? latestMeter;
  String? errorMessage;
  bool useSharps = initialUseSharps;
  _Screen screen = _Screen.tuner;
  SettingsItem selectedSetting = SettingsItem.device;

  final pitchSub = engine.pitchReadings.listen(smoother.add);
  final meterSub = engine.meterReadings.listen((r) => latestMeter = r);
  final errorSub = engine.errors.listen((e) => errorMessage = '${e.error}');

  void render() {
    final width = terminal.columns();
    if (screen == _Screen.settings) {
      final state = SettingsViewState(
        deviceName: engine.device.name,
        sampleRate: engine.inputConfig.sampleRate,
        canSwitchDevice: canSwitchDevice,
        channel: engine.channel,
        channelCount: engine.channelCount,
        a4: engine.a4,
        gateDb: engine.gateDb,
        useSharps: useSharps,
        selected: selectedSetting,
        meter: latestMeter,
      );
      stdout.write(settingsUi.render(state, terminalWidth: width));
      return;
    }

    final state = TunerViewState(
      deviceName: engine.device.name,
      sampleRate: engine.inputConfig.sampleRate,
      channel: engine.channel,
      channelCount: engine.channelCount,
      a4: engine.a4,
      gateDb: engine.gateDb,
      useSharps: useSharps,
      pitch: smoother.current(),
      rawClarity: smoother.rawClarity,
      meter: latestMeter,
      errorMessage: errorMessage,
    );
    stdout.write(tunerUi.render(state, terminalWidth: width));
  }

  final completer = Completer<_SessionExit>();

  void finish(_SessionExit reason) {
    if (!completer.isCompleted) completer.complete(reason);
  }

  Future<void> adjustSelected(int delta) async {
    switch (selectedSetting) {
      case SettingsItem.device:
        if (canSwitchDevice) {
          finish(_SessionExit.switchDevice);
        }
      case SettingsItem.channel:
        if (engine.channelCount > 1) {
          smoother.reset();
          final next =
              (engine.channel + delta + engine.channelCount) %
              engine.channelCount;
          await engine.setChannel(next);
        }
      case SettingsItem.a4:
        engine.setA4(engine.a4 + delta);
      case SettingsItem.gate:
        await engine.setGateDb(engine.gateDb + delta * 3.0);
      case SettingsItem.accidentals:
        useSharps = !useSharps;
    }
  }

  Future<void> handleSettingsInput(String text) async {
    if (text == 'q' || text == 'Q' || text == '\x03') {
      finish(_SessionExit.quit);
      return;
    }

    if (text == '\x1b' || text == 's' || text == 'S') {
      screen = _Screen.tuner;
      render();
      return;
    }

    const items = SettingsItem.values;
    if (text.contains('\x1b[A') || text == 'k' || text == 'K') {
      final idx = (selectedSetting.index - 1 + items.length) % items.length;
      selectedSetting = items[idx];
      render();
      return;
    }

    if (text.contains('\x1b[B') || text == 'j' || text == 'J') {
      final idx = (selectedSetting.index + 1) % items.length;
      selectedSetting = items[idx];
      render();
      return;
    }

    if (text.contains('\x1b[D') || text == 'h' || text == 'H' || text == '-') {
      if (selectedSetting != SettingsItem.device) {
        await adjustSelected(-1);
        render();
      }
      return;
    }

    if (text.contains('\x1b[C') ||
        text == 'l' ||
        text == 'L' ||
        text == '+' ||
        text == '=') {
      if (selectedSetting != SettingsItem.device) {
        await adjustSelected(1);
        render();
      }
      return;
    }

    if (text == '\r' || text == '\n' || text == ' ') {
      await adjustSelected(1);
      if (!completer.isCompleted) render();
      return;
    }

    if ((text == 'r' || text == 'R') && selectedSetting == SettingsItem.a4) {
      engine.setA4(440.0);
      render();
    }
  }

  Future<void> handleInput(List<int> bytes) async {
    if (completer.isCompleted) return;
    final text = utf8.decode(bytes, allowMalformed: true);

    if (screen == _Screen.settings) {
      await handleSettingsInput(text);
      return;
    }

    if (text.contains('q') || text.contains('Q') || text.contains('\x03')) {
      finish(_SessionExit.quit);
      return;
    }

    if (text.contains('s') || text.contains('S')) {
      screen = _Screen.settings;
      render();
    }
  }

  render();

  final inputSub = terminal.input.listen(handleInput);
  final sigintSub = ProcessSignal.sigint.watch().listen(
    (_) => finish(_SessionExit.quit),
  );
  final sigwinchSub = ProcessSignal.sigwinch.watch().listen((_) => render());
  final renderTimer = Timer.periodic(
    const Duration(milliseconds: 33),
    (_) => render(),
  );

  try {
    final result = await completer.future;
    return (exit: result, useSharps: useSharps);
  } finally {
    renderTimer.cancel();
    await sigwinchSub.cancel();
    await sigintSub.cancel();
    await inputSub.cancel();
    await errorSub.cancel();
    await meterSub.cancel();
    await pitchSub.cancel();
  }
}
