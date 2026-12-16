import 'tuner_mode.dart';

/// Immutable user-configurable tuner settings.
///
/// Serves as the single source of truth across [TunerEngine], the UI views,
/// and [SettingsStore] persistence.
class const TunerSettings({
  /// Preferred cpal input device ID, or `null` to prompt / use system default.
  final String? deviceId,

  /// Last-known human-readable name of [deviceId], used as a fallback if the
  /// OS reassigns a device ID across reconnects.
  final String? deviceName,

  /// Active 0-based hardware input channel index.
  final int channel = 0,

  /// Reference concert pitch A4 in Hz.
  final double a4 = defaultA4,

  /// Noise gate threshold in dBFS.
  final double gateDb = defaultGateDb,

  /// Whether accidentals are formatted as sharps (`#`) instead of flats (`b`).
  final bool useSharps = true,

  /// Instrument range the pitch detector is tuned for.
  final TunerMode mode = TunerMode.guitar,
}) {
  /// Config JSON schema version.
  static const int schemaVersion = 1;

  /// Default reference concert pitch A4 in Hz.
  static const double defaultA4 = 440.0;

  /// Lowest supported A4 reference pitch in Hz.
  static const double minA4 = 415.0;

  /// Highest supported A4 reference pitch in Hz.
  static const double maxA4 = 466.0;

  /// Default noise gate threshold in dBFS (tuned for electric guitar DI).
  static const double defaultGateDb = -55.0;

  /// Lowest supported noise gate threshold in dBFS.
  static const double minGateDb = -80.0;

  /// Highest supported noise gate threshold in dBFS.
  static const double maxGateDb = -15.0;

  /// Decodes settings from a JSON map, falling back to safe defaults and
  /// clamping out-of-range values.
  factory fromJson(Map<String, Object?> json) {
    final rawDeviceId = json['deviceId'];
    final rawDeviceName = json['deviceName'];
    final rawChannel = json['channel'];
    final rawA4 = json['a4'];
    final rawGateDb = json['gateDb'];
    final rawUseSharps = json['useSharps'];
    final rawMode = json['mode'];

    final channel = rawChannel is int && rawChannel >= 0 ? rawChannel : 0;
    final a4 = rawA4 is num && rawA4.isFinite
        ? rawA4.toDouble().clamp(minA4, maxA4)
        : defaultA4;
    final gateDb = rawGateDb is num && rawGateDb.isFinite
        ? rawGateDb.toDouble().clamp(minGateDb, maxGateDb)
        : defaultGateDb;

    return TunerSettings(
      deviceId: rawDeviceId is String && rawDeviceId.isNotEmpty
          ? rawDeviceId
          : null,
      deviceName: rawDeviceName is String && rawDeviceName.isNotEmpty
          ? rawDeviceName
          : null,
      channel: channel,
      a4: a4,
      gateDb: gateDb,
      useSharps: rawUseSharps is bool ? rawUseSharps : true,
      mode: TunerMode.values.asNameMap()[rawMode] ?? TunerMode.guitar,
    );
  }

  /// Whether [a4] is at the standard 440 Hz concert pitch.
  bool get isDefaultA4 => (a4 - defaultA4).abs() < 0.05;

  /// Compact accidental symbol (`'#'` or `'b'`).
  String get accidentalSymbol => useSharps ? '#' : 'b';

  /// Formatted A4 reference frequency (e.g. `'440 Hz'`).
  String get a4Label => '${a4.toStringAsFixed(0)} Hz';

  /// Formatted noise gate threshold (e.g. `'-55 dB'`).
  String get gateLabel => '${gateDb.toStringAsFixed(0)} dB';

  /// Encodes these settings into a JSON-compatible map.
  Map<String, Object?> toJson() => {
    'version': schemaVersion,
    'deviceId': ?deviceId,
    'deviceName': ?deviceName,
    'channel': channel,
    'a4': a4,
    'gateDb': gateDb,
    'useSharps': useSharps,
    'mode': mode.name,
  };

  /// Returns a copy of these settings with the specified fields updated.
  TunerSettings copyWith({
    String? deviceId,
    String? deviceName,
    int? channel,
    double? a4,
    double? gateDb,
    bool? useSharps,
    TunerMode? mode,
  }) {
    final nextChannel = channel ?? this.channel;
    return TunerSettings(
      deviceId: deviceId ?? this.deviceId,
      deviceName: deviceName ?? this.deviceName,
      channel: nextChannel < 0 ? 0 : nextChannel,
      a4: (a4 ?? this.a4).clamp(minA4, maxA4),
      gateDb: (gateDb ?? this.gateDb).clamp(minGateDb, maxGateDb),
      useSharps: useSharps ?? this.useSharps,
      mode: mode ?? this.mode,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TunerSettings &&
      other.deviceId == deviceId &&
      other.deviceName == deviceName &&
      other.channel == channel &&
      other.a4 == a4 &&
      other.gateDb == gateDb &&
      other.useSharps == useSharps &&
      other.mode == mode;

  @override
  int get hashCode =>
      Object.hash(deviceId, deviceName, channel, a4, gateDb, useSharps, mode);

  @override
  String toString() =>
      'TunerSettings(deviceId: $deviceId, deviceName: $deviceName, '
      'channel: $channel, a4: $a4, gateDb: $gateDb, useSharps: $useSharps, '
      'mode: ${mode.name})';
}
