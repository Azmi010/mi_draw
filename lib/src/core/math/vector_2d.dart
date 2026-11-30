// Vector2D is immutable (const class with final fields).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'dart:math' as math;

import '../model/point_2d.dart';
import 'math_utils.dart';

/// Immutable 2D vector in Cartesian coordinates.
class Vector2D {
  /// Creates a [Vector2D] with [x] and [y] components.
  const Vector2D(this.x, this.y);

  /// Creates a vector from [from] to [to].
  factory Vector2D.fromPoints(Point2D from, Point2D to) =>
      Vector2D(to.x - from.x, to.y - from.y);

  /// Creates a vector from a [point] relative to the origin.
  factory Vector2D.fromPoint(Point2D point) => Vector2D(point.x, point.y);

  /// Creates a vector with [radians] direction and optional [length].
  factory Vector2D.fromAngle(double radians, [double length = 1.0]) =>
      Vector2D(math.cos(radians) * length, math.sin(radians) * length);

  /// Zero vector `(0, 0)`.
  static const Vector2D zero = Vector2D(0, 0);

  /// Unit vector along +X `(1, 0)`.
  static const Vector2D unitX = Vector2D(1, 0);

  /// Unit vector along +Y `(0, 1)`.
  static const Vector2D unitY = Vector2D(0, 1);

  /// X component.
  final double x;

  /// Y component.
  final double y;

  /// Squared Euclidean length (`x^2 + y^2`).
  double get lengthSquared => x * x + y * y;

  /// Euclidean length (`sqrt(x^2 + y^2)`).
  double get length => math.sqrt(lengthSquared);

  /// Angle in radians in `[-pi, pi]` from the +X axis (`atan2(y, x)`).
  double get angle => math.atan2(y, x);

  /// Returns a unit-length vector in the same direction, or [Vector2D.zero]
  /// if the length is within [defaultMathEpsilon] of zero.
  Vector2D normalized() {
    final len = length;
    if (almostZero(len)) {
      return Vector2D.zero;
    }
    return Vector2D(x / len, y / len);
  }

  /// Dot product with [other].
  double dot(Vector2D other) => x * other.x + y * other.y;

  /// 2D scalar cross product (`x * other.y - y * other.x`).
  double cross(Vector2D other) => x * other.y - y * other.x;

  /// Returns a vector rotated by +90 degrees (`(-y, x)`).
  Vector2D perpendicular() => Vector2D(-y, x);

  /// Returns this vector rotated around the origin by [radians].
  Vector2D rotate(double radians) {
    final cosA = math.cos(radians);
    final sinA = math.sin(radians);
    return Vector2D(x * cosA - y * sinA, x * sinA + y * cosA);
  }

  /// Signed angle in radians from `this` to [other] in `[-pi, pi]`.
  double angleTo(Vector2D other) => math.atan2(cross(other), dot(other));

  /// Linearly interpolates between `this` and [other] by factor [t].
  Vector2D lerp(Vector2D other, double t) =>
      Vector2D(lerpDouble(x, other.x, t), lerpDouble(y, other.y, t));

  /// Converts this vector to a [Point2D].
  Point2D toPoint() => Point2D(x, y);

  /// Returns `true` if both components are within [epsilon] of [other].
  bool almostEquals(Vector2D other, [double epsilon = defaultMathEpsilon]) =>
      almostEqual(x, other.x, epsilon) && almostEqual(y, other.y, epsilon);

  /// Component-wise addition.
  Vector2D operator +(Vector2D other) => Vector2D(x + other.x, y + other.y);

  /// Component-wise subtraction.
  Vector2D operator -(Vector2D other) => Vector2D(x - other.x, y - other.y);

  /// Negation.
  Vector2D operator -() => Vector2D(-x, -y);

  /// Uniform scalar multiplication.
  Vector2D operator *(double scalar) => Vector2D(x * scalar, y * scalar);

  /// Uniform scalar division.
  Vector2D operator /(double scalar) => Vector2D(x / scalar, y / scalar);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Vector2D && other.x == x && other.y == y);

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'Vector2D($x, $y)';
}
