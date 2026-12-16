import 'dart:io';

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
      expect(
        smoother.current(t0.add(const Duration(milliseconds: 20)))!.note.name,
        'E2',
      );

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

  group('TunerSettings', () {
    test('clamps a4 and gateDb bounds in copyWith', () {
      const defaults = TunerSettings();
      expect(defaults.isDefaultA4, isTrue);

      final clamped = defaults.copyWith(a4: 500.0, gateDb: -100.0);
      expect(clamped.a4, TunerSettings.maxA4);
      expect(clamped.gateDb, TunerSettings.minGateDb);
      expect(clamped.isDefaultA4, isFalse);
    });

    test('round-trips through JSON and clamps invalid values', () {
      const original = TunerSettings(
        deviceId: 'coreaudio:scarlett',
        deviceName: 'Scarlett 2i2 4th Gen',
        channel: 2,
        a4: 432.0,
        gateDb: -49.0,
        useSharps: false,
      );

      final decoded = TunerSettings.fromJson(original.toJson());
      expect(decoded, original);

      final sanitized = TunerSettings.fromJson({
        'deviceId': '',
        'channel': -3,
        'a4': 999.0,
        'gateDb': -999.0,
        'useSharps': 'not-a-bool',
      });
      expect(sanitized.deviceId, isNull);
      expect(sanitized.channel, 0);
      expect(sanitized.a4, TunerSettings.maxA4);
      expect(sanitized.gateDb, TunerSettings.minGateDb);
      expect(sanitized.useSharps, isTrue);
    });
  });

  group('SettingsStore', () {
    test('resolves XDG_CONFIG_HOME and HOME paths cleanly', () {
      final xdg = SettingsStore.defaultConfigFile(
        environment: {'XDG_CONFIG_HOME': '/custom/cfg', 'HOME': '/users/alex'},
        isWindows: false,
      );
      expect(xdg.path, '/custom/cfg/tuna/config.json');

      final home = SettingsStore.defaultConfigFile(
        environment: {'HOME': '/users/alex'},
        isWindows: false,
      );
      expect(home.path, '/users/alex/.config/tuna/config.json');
    });

    test(
      'saves, loads, and falls back gracefully on missing/corrupt files',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('tuna_test_');
        addTearDown(() => tempDir.delete(recursive: true));

        final configFile = File('${tempDir.path}/tuna/config.json');
        final store = SettingsStore(file: configFile);

        // Missing file -> defaults.
        expect(await store.load(), const TunerSettings());

        // Save & reload round-trip.
        const saved = TunerSettings(
          deviceId: 'scarlett-id',
          deviceName: 'Scarlett 2i2 4th Gen',
          channel: 1,
          a4: 442.0,
          gateDb: -52.0,
          useSharps: false,
        );
        await store.save(saved);
        expect(await configFile.exists(), isTrue);
        expect(await store.load(), saved);

        // Corrupt JSON -> defaults without throwing.
        await configFile.writeAsString('{ not valid json');
        expect(await store.load(), const TunerSettings());
      },
    );
  });

  group('parseKey', () {
    test('decodes arrows, control keys, and chars', () {
      expect(parseKey([0x1b, 0x5b, 0x41]), isA<ArrowUpKey>());
      expect(parseKey([0x1b, 0x5b, 0x42]), isA<ArrowDownKey>());
      expect(parseKey([0x1b, 0x5b, 0x43]), isA<ArrowRightKey>());
      expect(parseKey([0x1b, 0x5b, 0x44]), isA<ArrowLeftKey>());
      expect(parseKey([0x03]), isA<CtrlCKey>());
      expect(parseKey([0x1b]), isA<EscapeKey>());
      expect(parseKey([0x0d]), isA<EnterKey>());
      expect(parseKey([0x20]), isA<SpaceKey>());
      expect(
        parseKey('s'.codeUnits),
        isA<CharKey>().having((k) => k.char, 'char', 's'),
      );
      expect(parseKey([]), isNull);
    });
  });

  group('TunerUi', () {
    test('renders idle and pitched frames cleanly', () {
      final ui = TunerUi();
      const idle = TunerViewState(
        deviceName: 'Scarlett 2i2 USB',
        sampleRate: 48000,
        channelCount: 2,
        settings: TunerSettings(),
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
        channelCount: 2,
        settings: const TunerSettings(channel: 1, useSharps: false),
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
        channelCount: 4,
        settings: TunerSettings(),
        selected: .device,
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
        channelCount: 4,
        settings: TunerSettings(channel: 1, a4: 442.0, useSharps: false),
        selected: .a4,
        meter: MeterReading([ChannelLevel(peak: 0.25, rms: 0.1)]),
      );

      final openFrame = ui.render(openState);
      expect(openFrame, contains('442 Hz'));
      expect(openFrame, contains('[r] reset'));
      expect(openFrame, contains('Flats (b)'));
      expect(openFrame, contains('OPEN'));
    });
  });

  group('ScreenStack & SettingsScreen', () {
    test('navigates rows, adjusts settings, and pops back to root', () async {
      double a4 = 440.0;
      bool popped = false;

      final root = TunerScreen(
        buildState: () => const TunerViewState(
          deviceName: 'Test Mic',
          sampleRate: 48000,
          channelCount: 1,
          settings: TunerSettings(),
          pitch: null,
          rawClarity: 0.0,
          meter: null,
        ),
        onOpenSettings: () {},
        onOpenMode: () {},
        onQuit: () {},
      );

      final stack = ScreenStack(initial: root);
      final settingsScreen = SettingsScreen(
        canSwitchDevice: false,
        buildState: (selected) => SettingsViewState(
          deviceName: 'Test Mic',
          sampleRate: 48000,
          canSwitchDevice: false,
          channelCount: 1,
          settings: TunerSettings(a4: a4),
          selected: selected,
          meter: null,
        ),
        onAdjustChannel: (_) {},
        onAdjustA4: (delta) => a4 += delta,
        onResetA4: () => a4 = 440.0,
        onAdjustGate: (_) {},
        onToggleAccidentals: () {},
        onSwitchDevice: () {},
        onBack: () {
          popped = true;
          stack.pop();
        },
        onQuit: () {},
      );

      stack.push(settingsScreen);
      expect(stack.current, same(settingsScreen));

      // Move down twice (device -> channel -> a4) and increment A4.
      await stack.current.onKey(const ArrowDownKey());
      await stack.current.onKey(const ArrowDownKey());
      expect(settingsScreen.selected, SettingsItem.a4);

      await stack.current.onKey(const ArrowRightKey());
      expect(a4, 441.0);

      // Reset A4 with 'r', then pop back with Escape.
      await stack.current.onKey(const CharKey('r'));
      expect(a4, 440.0);

      await stack.current.onKey(const EscapeKey());
      expect(popped, isTrue);
      expect(stack.current, same(root));
    });
  });

  group('TunerMode & ModeScreen', () {
    test('guitar and bass modes use the expected frequency limits', () {
      expect(TunerMode.guitar.minFrequency, 60.0);
      expect(TunerMode.guitar.highpassCutoff, 55.0);
      expect(TunerMode.bass.minFrequency, 25.0);
      expect(TunerMode.bass.highpassCutoff, 20.0);
    });

    test('mode persists through JSON and falls back to guitar', () {
      final json = const TunerSettings(mode: TunerMode.bass).toJson();
      expect(TunerSettings.fromJson(json).mode, TunerMode.bass);
      expect(TunerSettings.fromJson({'mode': 'nope'}).mode, TunerMode.guitar);
    });

    test(
      'selects a mode with the keyboard and renders the description',
      () async {
        TunerMode active = TunerMode.guitar;
        bool popped = false;
        final screen = ModeScreen(
          activeMode: () => active,
          onSelectMode: (m) => active = m,
          onBack: () => popped = true,
          onQuit: () {},
        );

        await screen.onKey(const ArrowDownKey());
        expect(screen.selected, TunerMode.bass);
        await screen.onKey(const EnterKey());
        expect(active, TunerMode.bass);
        expect(popped, isTrue);
        expect(screen.render(72), contains('very low'));

        popped = false;
        await screen.onKey(const CharKey('m'));
        expect(popped, isTrue);
      },
    );
  });

  group('runCli', () {
    test('prints version on --version and -v without launching app', () async {
      bool launched = false;
      for (final flag in ['--version', '-v']) {
        final out = StringBuffer();
        final err = StringBuffer();
        final code = await runCli(
          [flag],
          out: out,
          err: err,
          runApp: () async {
            launched = true;
            return 0;
          },
        );
        expect(code, 0);
        expect(out.toString().trim(), 'tuna $tunaVersion');
        expect(err.isEmpty, isTrue);
      }
      expect(launched, isFalse);
    });

    test('prints usage on --help and -h without launching app', () async {
      for (final flag in ['--help', '-h']) {
        final out = StringBuffer();
        final err = StringBuffer();
        final code = await runCli(
          [flag],
          out: out,
          err: err,
          runApp: () async => 99,
        );
        expect(code, 0);
        expect(out.toString(), contains('Usage: tuna [options]'));
        expect(out.toString(), contains('--version'));
        expect(err.isEmpty, isTrue);
      }
    });

    test('returns 64 and writes to stderr on invalid flags or args', () async {
      final out = StringBuffer();
      final err = StringBuffer();
      final code = await runCli(
        ['--nope'],
        out: out,
        err: err,
        runApp: () async => 0,
      );
      expect(code, 64);
      expect(out.isEmpty, isTrue);
      expect(err.toString(), contains('Could not find an option'));
      expect(err.toString(), contains('Usage: tuna [options]'));
    });

    test('launches app when called with no arguments', () async {
      bool launched = false;
      final code = await runCli(
        [],
        out: StringBuffer(),
        err: StringBuffer(),
        runApp: () async {
          launched = true;
          return 0;
        },
      );
      expect(code, 0);
      expect(launched, isTrue);
    });
  });
}
