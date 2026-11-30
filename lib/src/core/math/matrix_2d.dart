// Matrix2D is immutable (const class with final fields).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'dart:math' as math;

import '../model/point_2d.dart';
import 'math_utils.dart';
import 'vector_2d.dart';

/// Immutable 2D affine transformation matrix.
///
/// Represents the 3x3 matrix:
/// ```text
/// | a  c  tx |
/// | b  d  ty |
/// | 0  0  1  |
/// ```
/// Transforming a point `(x, y)` yields:
/// - `x' = a * x + c * y + tx`
/// - `y' = b * x + d * y + ty`
class Matrix2D {
  /// Creates a [Matrix2D] with explicit entries.
  const Matrix2D(this.a, this.b, this.c, this.d, this.tx, this.ty);

  /// Creates a translation matrix by `(dx, dy)`.
  factory Matrix2D.translation(double dx, double dy) =>
      Matrix2D(1, 0, 0, 1, dx, dy);

  /// Creates a scaling matrix by `(sx, sy)` (defaults `sy` to `sx`).
  factory Matrix2D.scaling(double sx, [double? sy]) =>
      Matrix2D(sx, 0, 0, sy ?? sx, 0, 0);

  /// Creates a rotation matrix by [radians], optionally around [center].
  factory Matrix2D.rotation(double radians, {Point2D? center}) {
    if (radians == 0) {
      return Matrix2D.identity;
    }
    final cosA = math.cos(radians);
    final sinA = math.sin(radians);
    if (center == null || (center.x == 0 && center.y == 0)) {
      return Matrix2D(cosA, sinA, -sinA, cosA, 0, 0);
    }
    final tx = center.x - center.x * cosA + center.y * sinA;
    final ty = center.y - center.x * sinA - center.y * cosA;
    return Matrix2D(cosA, sinA, -sinA, cosA, tx, ty);
  }

  /// Creates a skew matrix with [skewX] and [skewY] angles in radians.
  factory Matrix2D.skew(double skewX, double skewY) =>
      Matrix2D(1, math.tan(skewY), math.tan(skewX), 1, 0, 0);

  /// Identity matrix.
  static const Matrix2D identity = Matrix2D(1, 0, 0, 1, 0, 0);

  /// Scale X / cos(theta).
  final double a;

  /// Shear Y / sin(theta).
  final double b;

  /// Shear X / -sin(theta).
  final double c;

  /// Scale Y / cos(theta).
  final double d;

  /// Translation X.
  final double tx;

  /// Translation Y.
  final double ty;

  /// Determinant of the 2x2 linear part (`a * d - b * c`).
  double get determinant => a * d - b * c;

  /// Whether this matrix can be inverted (`|determinant| > defaultMathEpsilon`).
  bool get isInvertible => !almostZero(determinant);

  /// Multiplies `this * other`, so applying the result to a point is equivalent
  /// to applying [other] first and then `this`.
  Matrix2D multiply(Matrix2D other) => Matrix2D(
    a * other.a + c * other.b,
    b * other.a + d * other.b,
    a * other.c + c * other.d,
    b * other.c + d * other.d,
    a * other.tx + c * other.ty + tx,
    b * other.tx + d * other.ty + ty,
  );

  /// Post-multiplies by a translation `(dx, dy)`: `this * T(dx, dy)`.
  Matrix2D translated(double dx, double dy) =>
      multiply(Matrix2D.translation(dx, dy));

  /// Post-multiplies by a scaling `(sx, sy)`: `this * S(sx, sy)`.
  Matrix2D scaled(double sx, [double? sy]) =>
      multiply(Matrix2D.scaling(sx, sy));

  /// Post-multiplies by a rotation [radians] around optional [center].
  Matrix2D rotated(double radians, {Point2D? center}) =>
      multiply(Matrix2D.rotation(radians, center: center));

  /// Returns the inverse matrix, or `null` if [isInvertible] is `false`.
  Matrix2D? tryInverse() {
    final det = determinant;
    if (almostZero(det)) {
      return null;
    }
    final invDet = 1.0 / det;
    return Matrix2D(
      d * invDet,
      -b * invDet,
      -c * invDet,
      a * invDet,
      (c * ty - d * tx) * invDet,
      (b * tx - a * ty) * invDet,
    );
  }

  /// Returns the inverse matrix, or throws [StateError] if singular.
  Matrix2D inverse() {
    final inv = tryInverse();
    if (inv == null) {
      throw StateError('Matrix2D is singular and cannot be inverted.');
    }
    return inv;
  }

  /// Transforms [point] by this affine matrix.
  Point2D transformPoint(Point2D point) =>
      Point2D(a * point.x + c * point.y + tx, b * point.x + d * point.y + ty);

  /// Transforms [vector] by the 2x2 linear part (ignoring translation).
  Vector2D transformVector(Vector2D vector) =>
      Vector2D(a * vector.x + c * vector.y, b * vector.x + d * vector.y);

  /// Transforms all [points] into a new list.
  List<Point2D> transformPoints(Iterable<Point2D> points) =>
      points.map(transformPoint).toList();

  /// Returns `true` if all entries are within [epsilon] of [other].
  bool almostEquals(Matrix2D other, [double epsilon = defaultMathEpsilon]) =>
      almostEqual(a, other.a, epsilon) &&
      almostEqual(b, other.b, epsilon) &&
      almostEqual(c, other.c, epsilon) &&
      almostEqual(d, other.d, epsilon) &&
      almostEqual(tx, other.tx, epsilon) &&
      almostEqual(ty, other.ty, epsilon);

  /// Matrix composition `this * other`.
  Matrix2D operator *(Matrix2D other) => multiply(other);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Matrix2D &&
          other.a == a &&
          other.b == b &&
          other.c == c &&
          other.d == d &&
          other.tx == tx &&
          other.ty == ty);

  @override
  int get hashCode => Object.hash(a, b, c, d, tx, ty);

  @override
  String toString() => 'Matrix2D($a, $b, $c, $d, $tx, $ty)';
}
