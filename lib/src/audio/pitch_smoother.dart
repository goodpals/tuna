import 'package:hum/hum.dart';

/// Immutable smoothed pitch snapshot ready for display.
class const SmoothedPitch({
  required final double frequency,
  required final Note note,
  required final double cents,
  required final double clarity,
  required final bool isLive,
  required final double inTuneThresholdCents,
}) {
  /// Whether the detected pitch is within the in-tune tolerance window.
  bool get isInTune => cents.abs() <= inTuneThresholdCents;

  /// Formatted fundamental frequency (e.g. `'82.41 Hz'`).
  String get frequencyLabel => '${frequency.toStringAsFixed(2)} Hz';

  /// Signed cents deviation (e.g. `'+0.4 c'`, `'-3.2 c'`).
  String get centsLabel =>
      '${cents >= 0 ? '+' : ''}${cents.toStringAsFixed(1)} c';
}

/// Smooths raw [PitchReading]s for steady tuner display:
/// - 3-sample median filter on frequency to reject single-hop octave glitches
/// - EMA smoothing on frequency/cents (snapping immediately on note change)
/// - Short hold window across brief unpitched dropouts before clearing
class PitchSmoother({
  final Duration holdDuration = const Duration(milliseconds: 500),
  final double alpha = 0.25,
  final double inTuneThresholdCents = 3.0,
}) {
  final List<double> _recentHz = [];
  DateTime? _lastPitchAt;
  double? _smoothedHz;
  double? _smoothedCents;
  double _clarity = 0.0;
  Note? _note;
  bool _live = false;

  /// Most recent raw clarity reported by the detector, even when unpitched.
  double get rawClarity => _clarity;

  /// Incorporates a new [PitchReading] from the pitch detector.
  void add(PitchReading reading, [DateTime? now]) {
    final timestamp = now ?? DateTime.now();
    if (!reading.hasPitch) {
      _live = false;
      _clarity = reading.clarity;
      return;
    }

    _lastPitchAt = timestamp;
    _live = true;
    _clarity = reading.clarity;

    _recentHz.add(reading.frequency);
    if (_recentHz.length > 3) _recentHz.removeAt(0);
    final medianHz = _median(_recentHz);

    final midi = hzToMidi(medianHz, reading.a4);
    final rounded = midi.round();
    final cents = (midi - rounded) * 100.0;

    if (_note?.midi != rounded ||
        _note?.a4 != reading.a4 ||
        _smoothedHz == null) {
      // Snap immediately when switching notes or reference pitch.
      _note = Note(rounded, reading.a4);
      _smoothedHz = medianHz;
      _smoothedCents = cents;
    } else {
      _smoothedHz = _smoothedHz! * (1.0 - alpha) + medianHz * alpha;
      _smoothedCents = _smoothedCents! * (1.0 - alpha) + cents * alpha;
    }
  }

  /// Returns the current smoothed display snapshot, or `null` once the hold
  /// window expires.
  SmoothedPitch? current([DateTime? now]) {
    final lastAt = _lastPitchAt;
    if (lastAt == null || _note == null || _smoothedHz == null) return null;

    final timestamp = now ?? DateTime.now();
    if (timestamp.difference(lastAt) > holdDuration) {
      reset();
      return null;
    }

    return SmoothedPitch(
      frequency: _smoothedHz!,
      note: _note!,
      cents: _smoothedCents!,
      clarity: _clarity,
      isLive: _live,
      inTuneThresholdCents: inTuneThresholdCents,
    );
  }

  /// Clears all smoothing state.
  void reset() {
    _recentHz.clear();
    _lastPitchAt = null;
    _smoothedHz = null;
    _smoothedCents = null;
    _note = null;
    _live = false;
  }

  static double _median(List<double> values) {
    if (values.length == 1) return values[0];
    if (values.length == 2) return (values[0] + values[1]) * 0.5;

    final a = values[0];
    final b = values[1];
    final c = values[2];

    if ((a >= b && a <= c) || (a <= b && a >= c)) return a;
    if ((b >= a && b <= c) || (b <= a && b >= c)) return b;

    return c;
  }
}
