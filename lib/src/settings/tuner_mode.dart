/// Instrument range the pitch detector is tuned for.
enum TunerMode {
  guitar(
    label: 'Guitar',
    description: 'Standard 6-string guitar tunings (detects above 60 Hz).',
    minFrequency: 60.0,
    highpassCutoff: 55.0,
  ),
  bass(
    label: 'Bass / Extended Range',
    description:
        'Bass guitars, and guitars tuned very low (detects above 25 Hz).',
    minFrequency: 25.0,
    highpassCutoff: 20.0,
  );

  TunerMode({
    required this.label,
    required this.description,
    required this.minFrequency,
    required this.highpassCutoff,
  });

  /// Display name shown in the UI.
  final String label;

  /// Compact name for the tuner footer.
  String get shortLabel => switch (this) {
    guitar => 'Guitar',
    bass => 'Bass',
  };

  /// One-line explanation of when to use this mode.
  final String description;

  /// Lowest fundamental the pitch detector will report, in Hz.
  final double minFrequency;

  /// High-pass filter cutoff applied before detection, in Hz.
  final double highpassCutoff;
}
