import 'dart:math';

/// A first-order low-pass filter.
class LowPassFilter {
  double _lastValue;
  double _alpha;

  LowPassFilter(double alpha, [double initValue = 0.0])
      : _alpha = alpha,
        _lastValue = initValue;

  double filter(double value) {
    double result = _alpha * value + (1.0 - _alpha) * _lastValue;
    _lastValue = result;
    return result;
  }

  void setAlpha(double alpha) {
    if (alpha <= 0.0 || alpha > 1.0) {
      throw ArgumentError("alpha must be in (0, 1]");
    }
    _alpha = alpha;
  }

  double get lastValue => _lastValue;
}

/// The One Euro Filter is an adaptive low-pass filter for noisy signals.
///
/// It aims to reduce jitter at low speeds while maintaining low lag at high speeds.
class OneEuroFilter {
  final double freq;
  final double minCutoff;
  final double beta;
  final double dCutoff;

  final LowPassFilter _xFilter;
  final LowPassFilter _dxFilter;
  double _lastTime;

  OneEuroFilter({
    this.freq = 60.0,
    this.minCutoff = 1.0,
    this.beta = 0.0,
    this.dCutoff = 1.0,
  })  : _xFilter = LowPassFilter(_alpha(freq, minCutoff)),
        _dxFilter = LowPassFilter(_alpha(freq, dCutoff)),
        _lastTime = -1.0;

  static double _alpha(double freq, double cutoff) {
    double te = 1.0 / freq;
    double tau = 1.0 / (2.0 * pi * cutoff);
    return 1.0 / (1.0 + tau / te);
  }

  double filter(double value, {double? timestamp}) {
    // Estimate frequency if timestamp is provided
    double currentFreq = freq;
    if (_lastTime != -1.0 && timestamp != null) {
      double te = timestamp - _lastTime;
      if (te > 0) currentFreq = 1.0 / te;
    }
    _lastTime = timestamp ?? -1.0;

    // Filter the derivative to estimate speed
    double prevValue = _xFilter.lastValue;
    double dx = (value - prevValue) * currentFreq;
    double edx = _dxFilter.filter(dx);

    // Compute the adaptive cutoff frequency
    double cutoff = minCutoff + beta * edx.abs();

    // Filter the signal
    _xFilter.setAlpha(_alpha(currentFreq, cutoff));
    return _xFilter.filter(value);
  }
}

/// A 2D version of the One Euro Filter for (x, y) coordinates.
class OneEuroFilter2D {
  final OneEuroFilter xFilter;
  final OneEuroFilter yFilter;

  OneEuroFilter2D({
    double freq = 60.0,
    double minCutoff = 1.0,
    double beta = 0.5, // Increased beta for responsiveness in gaze tracking
    double dCutoff = 1.0,
  })  : xFilter = OneEuroFilter(freq: freq, minCutoff: minCutoff, beta: beta, dCutoff: dCutoff),
        yFilter = OneEuroFilter(freq: freq, minCutoff: minCutoff, beta: beta, dCutoff: dCutoff);

  Point<double> filter(double x, double y, {double? timestamp}) {
    double filteredX = xFilter.filter(x, timestamp: timestamp);
    double filteredY = yFilter.filter(y, timestamp: timestamp);
    return Point(filteredX, filteredY);
  }
}
