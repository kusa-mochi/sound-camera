import 'dart:typed_data';

typedef ElapsedMicroseconds = int Function();

class TempoPixelSampler {
  TempoPixelSampler(this._elapsedMicroseconds);

  final ElapsedMicroseconds _elapsedMicroseconds;
  int? _lastSampleElapsedMicroseconds;
  List<Uint8List> _planeValues = const <Uint8List>[];

  List<Uint8List> get planeValues => _planeValues;

  bool captureIfDue(Iterable<Uint8List> planeValues, int tempo) {
    if (tempo <= 0) {
      throw RangeError.range(tempo, 1, null, 'tempo');
    }

    final elapsedMicroseconds = _elapsedMicroseconds();
    final lastSampleElapsedMicroseconds = _lastSampleElapsedMicroseconds;
    final intervalMicroseconds =
        Duration.microsecondsPerSecond * Duration.secondsPerMinute ~/ tempo;
    if (lastSampleElapsedMicroseconds != null) {
      final elapsedSinceLastSample =
          elapsedMicroseconds - lastSampleElapsedMicroseconds;
      if (elapsedSinceLastSample >= 0 &&
          elapsedSinceLastSample < intervalMicroseconds) {
        return false;
      }
    }

    _lastSampleElapsedMicroseconds = elapsedMicroseconds;
    // The stream does not retain image buffers after the callback returns.
    _planeValues = List<Uint8List>.unmodifiable(
      planeValues.map(Uint8List.fromList),
    );
    return true;
  }

  void reset() {
    _lastSampleElapsedMicroseconds = null;
    _planeValues = const <Uint8List>[];
  }
}
