import 'dart:async';

import 'package:hum/hum.dart';
import 'package:hum/io.dart';
import 'package:hum_cpal/hum_cpal.dart';

import '../settings/tuner_mode.dart';
import '../settings/tuner_settings.dart';

/// Live audio capture and pitch detection engine backed by `hum` + `hum_cpal`.
///
/// Tuned by default for a 6-string electric guitar plugged in via DI
/// ([TunerMode.guitar]); [TunerMode.bass] extends the low end for bass and
/// very low tunings:
/// - Highpass + lowpass (1200 Hz) band-limit to remove sub-bass/DC/mains thumps
///   and bright pick transients while keeping fundamentals clean.
/// - YIN [PitchDetector] with a 2048-sample window for steady low-E / drop
///   tuning tracking.
class TunerEngine._({
  /// The active cpal input device.
  required final CpalDeviceInfo device,

  /// The default input stream configuration for [device].
  required final CpalDefaultConfig inputConfig,
  required final IsolateAudioHost _host,
  required var int _channel,
  required var double _a4,
  required var double _gateDb,
  required var TunerMode _mode,
}) {
  static const int _vectorSize = 64;
  static const int _bufferFrames = 2048;

  final StreamController<PitchReading> _pitchController =
      StreamController<PitchReading>.broadcast();
  final StreamController<MeterReading> _meterController =
      StreamController<MeterReading>.broadcast();

  StreamSubscription<PitchReading>? _pitchSub;
  StreamSubscription<MeterReading>? _meterSub;

  /// Active 0-based hardware input channel index.
  int get channel => _channel;

  /// Total number of channels exposed by [device].
  int get channelCount => inputConfig.channels;

  /// Reference concert pitch A4 in Hz.
  double get a4 => _a4;

  /// Noise gate threshold in dBFS.
  double get gateDb => _gateDb;

  /// Current instrument detection mode.
  TunerMode get mode => _mode;

  /// Stream of YIN pitch readings from the audio engine.
  Stream<PitchReading> get pitchReadings => _pitchController.stream;

  /// Stream of peak/RMS level readings from the audio engine.
  Stream<MeterReading> get meterReadings => _meterController.stream;

  /// Stream of playback/capture errors reported by the audio host.
  Stream<AudioPlaybackError> get errors => _host.playbackErrors;

  /// Probes the host for all usable audio input devices.
  static List<CpalDeviceInfo> probeInputDevices() {
    final snapshot = CpalHostSnapshot.probe();
    return [
      for (final d in snapshot.devices)
        if (d.defaultInput != null) d,
    ];
  }

  /// Spawns an [IsolateAudioHost], compiles the initial tuner graph, and starts
  /// live capture from [device].
  static Future<TunerEngine> start({
    required CpalDeviceInfo device,
    int channel = 0,
    double a4 = 440.0,
    double gateDb = -55.0,
    TunerMode mode = TunerMode.guitar,
  }) async {
    final inCfg = device.defaultInput;
    if (inCfg == null) {
      throw StateError('Device "${device.name}" has no default input config.');
    }

    final safeChannel = channel.clamp(0, inCfg.channels - 1);
    final context = ProcessContext(
      sampleRate: inCfg.sampleRate,
      vectorSize: _vectorSize,
    );

    final host = await IsolateAudioHost.spawn(
      context: context,
      telemetryInterval: const Duration(milliseconds: 25),
    );

    final engine = TunerEngine._(
      device: device,
      inputConfig: inCfg,
      host: host,
      channel: safeChannel,
      a4: a4,
      gateDb: gateDb,
      mode: mode,
    );

    try {
      await engine._applyGraph();

      final input = CpalAudioInput(
        numChannels: inCfg.channels,
        vectorSize: _vectorSize,
        deviceId: device.id,
        bufferFrames: _bufferFrames,
      );
      await host.startPlayback(input: input);
      return engine;
    } catch (_) {
      await engine.dispose();
      rethrow;
    }
  }

  /// Updates the active hardware input channel (0-based) without restarting
  /// the hardware stream.
  Future<void> setChannel(int channel) async {
    final next = channel.clamp(0, inputConfig.channels - 1);
    if (next == _channel) return;
    _channel = next;
    await _applyGraph();
  }

  /// Cycles to the next available input channel.
  Future<void> nextChannel() => setChannel((_channel + 1) % channelCount);

  /// Updates the A4 reference pitch in Hz.
  void setA4(double a4) {
    final clamped = a4.clamp(TunerSettings.minA4, TunerSettings.maxA4);
    if (clamped == _a4) return;
    _a4 = clamped;
  }

  /// Updates the noise gate threshold in dBFS.
  Future<void> setGateDb(double gateDb) async {
    final clamped = gateDb.clamp(
      TunerSettings.minGateDb,
      TunerSettings.maxGateDb,
    );
    if (clamped == _gateDb) return;
    _gateDb = clamped;
    await _applyGraph();
  }

  /// Switches the detection mode between guitar and bass.
  Future<void> setMode(TunerMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    await _applyGraph();
  }

  Future<void> _applyGraph() async {
    final mic = In.mono(_channel);

    // Band-limit the input based on detection mode, to strip DC/sub-rumble
    // and bright pick transients before YIN pitch detection.
    final hpf = SvfFilter(
      input: mic.outlet,
      cutoff: .value(_mode.highpassCutoff),
    ).highpass;
    final lpf = SvfFilter(
      input: hpf,
      cutoff: const .value(1200.0),
    ).lowpass;

    final meter = Meter.mono(input: lpf);
    final detector = PitchDetector(
      input: meter.outlet,
      minRms: _gateDb.db,
      windowSize: 2048,
      hopSize: 256,
      minFrequency: _mode.minFrequency,
      maxFrequency: 1000.0,
      threshold: 0.15,
      a4: _a4,
    );
    final out = Out.mono(detector.audio);

    final diagnostics = _host.setGraph(root: out);
    if (diagnostics.isNotEmpty) {
      throw StateError('Tuner graph validation failed: $diagnostics');
    }

    await _meterSub?.cancel();
    await _pitchSub?.cancel();

    final meterChannel = _host.telemetryOf(meter);
    final pitchChannel = _host.telemetryOf(detector);

    _meterSub = meterChannel?.stream.listen(_meterController.add);
    _pitchSub = pitchChannel?.stream.listen((reading) {
      _pitchController.add(
        PitchReading(
          frequency: reading.frequency,
          clarity: reading.clarity,
          a4: _a4,
        ),
      );
    });
  }

  /// Stops audio capture and releases all host/stream resources.
  Future<void> dispose() async {
    await _pitchSub?.cancel();
    await _meterSub?.cancel();
    _pitchSub = null;
    _meterSub = null;

    await _host.stopPlayback();
    await _host.dispose();

    await _pitchController.close();
    await _meterController.close();
  }
}
