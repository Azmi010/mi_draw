import 'dart:math' as math;

/// Default tolerance for floating-point geometry comparisons (`1e-6`).
const double defaultMathEpsilon = 1e-6;

/// Full circle in radians (`2 * pi`).
const double twoPi = math.pi * 2.0;

/// Returns `true` if `|a - b| <= epsilon`.
bool almostEqual(double a, double b, [double epsilon = defaultMathEpsilon]) =>
    (a - b).abs() <= epsilon;

/// Returns `true` if `|value| <= epsilon`.
bool almostZero(double value, [double epsilon = defaultMathEpsilon]) =>
    value.abs() <= epsilon;

/// Clamps [value] to the inclusive range `[min, max]`.
double clampDouble(double value, double min, double max) {
  if (value < min) {
    return min;
  }
  if (value > max) {
    return max;
  }
  return value;
}

/// Linearly interpolates between [a] and [b] by factor [t].
double lerpDouble(double a, double b, double t) => a + (b - a) * t;

/// Converts [degrees] to radians.
double degreesToRadians(double degrees) => degrees * (math.pi / 180.0);

/// Converts [radians] to degrees.
double radiansToDegrees(double radians) => radians * (180.0 / math.pi);

/// Normalizes [radians] to the half-open interval `[0, 2 * pi)`.
double normalizeAngle(double radians) {
  final mod = radians % twoPi;
  return mod < 0 ? mod + twoPi : mod;
}

/// Normalizes [radians] to the interval `[-pi, pi)`.
double normalizeAngleSigned(double radians) {
  var normalized = (radians + math.pi) % twoPi;
  if (normalized < 0) {
    normalized += twoPi;
  }
  return normalized - math.pi;
}
