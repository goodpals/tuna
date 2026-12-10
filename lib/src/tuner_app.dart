import 'dart:async';
import 'dart:io' show ProcessSignal, stderr, stdout;

import 'package:hum/hum.dart';
import 'package:hum_cpal/hum_cpal.dart';

import 'audio/pitch_smoother.dart';
import 'audio/tuner_engine.dart';
import 'screens/settings_screen.dart';
import 'screens/tuner_screen.dart';
import 'settings/tuner_settings.dart';
import 'ui/device_picker.dart';
import 'ui/keys.dart';
import 'ui/screen.dart';
import 'ui/settings_ui.dart';
import 'ui/terminal.dart';
import 'ui/tuner_ui.dart';

enum _SessionExit { quit, switchDevice }

/// Top-level interactive CLI controller coordinating device selection,
/// [TunerEngine], [TunerSettings], and the [ScreenStack].
class TunerApp({
  final TunerSettings initialSettings = const TunerSettings(),
}) {
  late TunerSettings _settings = initialSettings;

  /// Runs the interactive tuner application and returns the process exit code.
  Future<int> run() async {
    List<CpalDeviceInfo> devices = TunerEngine.probeInputDevices();
    if (devices.isEmpty) {
      stderr.writeln('No audio input devices found.');
      return 1;
    }

    final terminal = TerminalSession.enter();
    String? startupError;
    int exitCode = 0;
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
          initialDeviceId: activeDevice?.id ?? _settings.deviceId,
          terminalWidth: terminal.columns(),
        );

        if (picked == null) {
          if (!isSwitching) break;
          // Cancelled device switch — resume previous device.
        } else {
          final deviceChanged = activeDevice?.id != picked.id;
          activeDevice = picked;
          _settings = _settings.copyWith(
            deviceId: picked.id,
            channel: deviceChanged ? 0 : _settings.channel,
          );
        }

        final device = activeDevice;
        final TunerEngine engine;
        try {
          engine = await TunerEngine.start(
            device: device,
            channel: _settings.channel,
            a4: _settings.a4,
            gateDb: _settings.gateDb,
          );
        } catch (e) {
          startupError =
              'Failed to start audio capture on "${device.name}": $e';
          exitCode = 1;
          break;
        }

        final _SessionExit result;
        try {
          _settings = _settings.copyWith(channel: engine.channel);
          result = await _runSession(
            terminal: terminal,
            engine: engine,
            canSwitchDevice: devices.length > 1,
          );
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
    return exitCode;
  }

  Future<_SessionExit> _runSession({
    required TerminalSession terminal,
    required TunerEngine engine,
    required bool canSwitchDevice,
  }) async {
    final smoother = PitchSmoother();
    final completer = Completer<_SessionExit>();

    MeterReading? latestMeter;
    String? errorMessage;

    final pitchSub = engine.pitchReadings.listen(smoother.add);
    final meterSub = engine.meterReadings.listen((r) => latestMeter = r);
    final errorSub = engine.errors.listen((e) => errorMessage = '${e.error}');

    void finish(_SessionExit reason) {
      if (!completer.isCompleted) completer.complete(reason);
    }

    late final ScreenStack stack;

    SettingsScreen createSettingsScreen() => SettingsScreen(
      canSwitchDevice: canSwitchDevice,
      buildState: (selected) => SettingsViewState(
        deviceName: engine.device.name,
        sampleRate: engine.inputConfig.sampleRate,
        canSwitchDevice: canSwitchDevice,
        channelCount: engine.channelCount,
        settings: _settings,
        selected: selected,
        meter: latestMeter,
      ),
      onAdjustChannel: (delta) async {
        if (engine.channelCount <= 1) return;
        smoother.reset();
        final next =
            (engine.channel + delta + engine.channelCount) %
            engine.channelCount;
        await engine.setChannel(next);
        _settings = _settings.copyWith(channel: engine.channel);
      },
      onAdjustA4: (delta) {
        engine.setA4(engine.a4 + delta);
        _settings = _settings.copyWith(a4: engine.a4);
      },
      onResetA4: () {
        engine.setA4(TunerSettings.defaultA4);
        _settings = _settings.copyWith(a4: engine.a4);
      },
      onAdjustGate: (deltaDb) async {
        await engine.setGateDb(engine.gateDb + deltaDb);
        _settings = _settings.copyWith(gateDb: engine.gateDb);
      },
      onToggleAccidentals: () {
        _settings = _settings.copyWith(useSharps: !_settings.useSharps);
      },
      onSwitchDevice: () => finish(.switchDevice),
      onBack: stack.pop,
      onQuit: () => finish(.quit),
    );

    stack = ScreenStack(
      initial: TunerScreen(
        buildState: () => TunerViewState(
          deviceName: engine.device.name,
          sampleRate: engine.inputConfig.sampleRate,
          channelCount: engine.channelCount,
          settings: _settings,
          pitch: smoother.current(),
          rawClarity: smoother.rawClarity,
          meter: latestMeter,
          errorMessage: errorMessage,
        ),
        onOpenSettings: () => stack.push(createSettingsScreen()),
        onQuit: () => finish(.quit),
      ),
    );

    void render() => stdout.write(stack.current.render(terminal.columns()));

    Future<void> handleInput(List<int> bytes) async {
      if (completer.isCompleted) return;
      final key = parseKey(bytes);
      if (key == null) return;

      if (key is CtrlCKey) {
        finish(.quit);
        return;
      }

      await stack.current.onKey(key);
      if (!completer.isCompleted) render();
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
      return await completer.future;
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
}
