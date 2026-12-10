/// Immutable user-configurable tuner settings.
///
/// Serves as the single source of truth across [TunerEngine], the UI views,
/// and (in a future step) local config persistence.
class const TunerSettings({
  /// Preferred cpal input device ID, or `null` to prompt / use system default.
  final String? deviceId,

  /// Active 0-based hardware input channel index.
  final int channel = 0,

  /// Reference concert pitch A4 in Hz.
  final double a4 = defaultA4,

  /// Noise gate threshold in dBFS.
  final double gateDb = defaultGateDb,

  /// Whether accidentals are formatted as sharps (`#`) instead of flats (`b`).
  final bool useSharps = true,
}) {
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

  /// Whether [a4] is at the standard 440 Hz concert pitch.
  bool get isDefaultA4 => (a4 - defaultA4).abs() < 0.05;

  /// Returns a copy of these settings with the specified fields updated.
  TunerSettings copyWith({
    String? deviceId,
    int? channel,
    double? a4,
    double? gateDb,
    bool? useSharps,
  }) => TunerSettings(
    deviceId: deviceId ?? this.deviceId,
    channel: channel ?? this.channel,
    a4: (a4 ?? this.a4).clamp(minA4, maxA4),
    gateDb: (gateDb ?? this.gateDb).clamp(minGateDb, maxGateDb),
    useSharps: useSharps ?? this.useSharps,
  );

  @override
  bool operator ==(Object other) =>
      other is TunerSettings &&
      other.deviceId == deviceId &&
      other.channel == channel &&
      other.a4 == a4 &&
      other.gateDb == gateDb &&
      other.useSharps == useSharps;

  @override
  int get hashCode => Object.hash(deviceId, channel, a4, gateDb, useSharps);

  @override
  String toString() =>
      'TunerSettings(deviceId: $deviceId, channel: $channel, '
      'a4: $a4, gateDb: $gateDb, useSharps: $useSharps)';
}
