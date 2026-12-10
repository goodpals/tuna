import 'package:hum/hum.dart';
import 'package:test/test.dart';
import 'package:tuna/tuna.dart';

void main() {
  group('PitchSmoother', () {
    test('returns null before any pitched reading arrives', () {
      final smoother = PitchSmoother();
      final t0 = DateTime(2026);

      expect(smoother.current(t0), isNull);

      smoother.add(const PitchReading(frequency: 0.0, clarity: 0.2), t0);
      expect(smoother.current(t0), isNull);
      expect(smoother.rawClarity, closeTo(0.2, 1e-6));
    });

    test('rejects single-hop octave glitch via 3-sample median', () {
      final smoother = PitchSmoother(alpha: 1.0);
      final t0 = DateTime(2026);

      smoother.add(const PitchReading(frequency: 82.41, clarity: 0.95), t0);
      smoother.add(
        const PitchReading(frequency: 164.81, clarity: 0.90),
        t0.add(const Duration(milliseconds: 20)),
      );
      smoother.add(
        const PitchReading(frequency: 82.41, clarity: 0.95),
        t0.add(const Duration(milliseconds: 40)),
      );

      final result = smoother.current(t0.add(const Duration(milliseconds: 40)));
      expect(result, isNotNull);
      expect(result!.note.name, 'E2');
      expect(result.frequency, closeTo(82.41, 0.05));
      expect(result.isInTune, isTrue);
    });

    test('snaps immediately when changing notes', () {
      final smoother = PitchSmoother(alpha: 0.2);
      final t0 = DateTime(2026);

      for (int i = 0; i < 3; i++) {
        smoother.add(
          const PitchReading(frequency: 82.41, clarity: 0.95),
          t0.add(Duration(milliseconds: i * 10)),
        );
      }
      expect(smoother.current(t0.add(const Duration(milliseconds: 20)))!.note.name, 'E2');

      // Feed two readings of A2 (110 Hz) so the 3-sample median switches to A2.
      smoother.add(
        const PitchReading(frequency: 110.0, clarity: 0.95),
        t0.add(const Duration(milliseconds: 30)),
      );
      smoother.add(
        const PitchReading(frequency: 110.0, clarity: 0.95),
        t0.add(const Duration(milliseconds: 40)),
      );

      final result = smoother.current(t0.add(const Duration(milliseconds: 40)));
      expect(result!.note.name, 'A2');
      expect(result.frequency, closeTo(110.0, 0.01));
    });

    test('holds last pitch briefly across dropouts then clears', () {
      final smoother = PitchSmoother(
        holdDuration: const Duration(milliseconds: 400),
      );
      final t0 = DateTime(2026);

      smoother.add(const PitchReading(frequency: 110.0, clarity: 0.95), t0);
      smoother.add(
        const PitchReading(frequency: 0.0, clarity: 0.1),
        t0.add(const Duration(milliseconds: 100)),
      );

      final held = smoother.current(t0.add(const Duration(milliseconds: 250)));
      expect(held, isNotNull);
      expect(held!.isLive, isFalse);
      expect(held.note.name, 'A2');

      final expired = smoother.current(
        t0.add(const Duration(milliseconds: 500)),
      );
      expect(expired, isNull);
    });
  });

  group('TunerUi', () {
    test('renders idle and pitched frames cleanly', () {
      final ui = TunerUi();
      const idle = TunerViewState(
        deviceName: 'Scarlett 2i2 USB',
        sampleRate: 48000,
        channel: 0,
        channelCount: 2,
        a4: 440.0,
        gateDb: -55.0,
        useSharps: true,
        pitch: null,
        rawClarity: 0.0,
        meter: null,
      );

      final idleFrame = ui.render(idle);
      expect(idleFrame, contains('TUNA'));
      expect(idleFrame, contains('Scarlett 2i2 USB'));
      expect(idleFrame, contains('Play a note to tune'));

      final pitched = TunerViewState(
        deviceName: 'Scarlett 2i2 USB',
        sampleRate: 48000,
        channel: 1,
        channelCount: 2,
        a4: 440.0,
        gateDb: -55.0,
        useSharps: false,
        pitch: SmoothedPitch(
          frequency: 82.41,
          note: Note.parse('E2'),
          cents: 0.1,
          clarity: 0.97,
          isLive: true,
          inTuneThresholdCents: 3.0,
        ),
        rawClarity: 0.97,
        meter: const MeterReading([ChannelLevel(peak: 0.25, rms: 0.1)]),
      );

      final pitchedFrame = ui.render(pitched);
      expect(pitchedFrame, contains('82.41 Hz'));
      expect(pitchedFrame, contains('IN TUNE'));
      expect(pitchedFrame, contains('Ch 2/2'));
      expect(pitchedFrame, contains('Settings'));
    });
  });

  group('SettingsUi', () {
    test('renders settings rows and gate open/gated status', () {
      final ui = SettingsUi();
      const gatedState = SettingsViewState(
        deviceName: 'Scarlett 2i2 4th Gen',
        sampleRate: 48000,
        canSwitchDevice: true,
        channel: 0,
        channelCount: 4,
        a4: 440.0,
        gateDb: -55.0,
        useSharps: true,
        selected: SettingsItem.device,
        meter: MeterReading([ChannelLevel(peak: 0.0005, rms: 0.0002)]),
      );

      final gatedFrame = ui.render(gatedState);
      expect(gatedFrame, contains('Settings'));
      expect(gatedFrame, contains('Scarlett 2i2 4th Gen'));
      expect(gatedFrame, contains('Ch 1 / 4'));
      expect(gatedFrame, contains('440 Hz'));
      expect(gatedFrame, contains('-55 dB'));
      expect(gatedFrame, contains('GATED'));

      const openState = SettingsViewState(
        deviceName: 'Scarlett 2i2 4th Gen',
        sampleRate: 48000,
        canSwitchDevice: true,
        channel: 1,
        channelCount: 4,
        a4: 442.0,
        gateDb: -55.0,
        useSharps: false,
        selected: SettingsItem.a4,
        meter: MeterReading([ChannelLevel(peak: 0.25, rms: 0.1)]),
      );

      final openFrame = ui.render(openState);
      expect(openFrame, contains('442 Hz'));
      expect(openFrame, contains('[r] reset'));
      expect(openFrame, contains('Flats (b)'));
      expect(openFrame, contains('OPEN'));
    });
  });
}
