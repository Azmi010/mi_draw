import 'dart:math' as math;

import '../model/point_2d.dart';
import 'math_utils.dart';
import 'vector_2d.dart';

/// Convenience math operators on [Point2D].
extension Point2DMath on Point2D {
  /// Translates this point by [offset].
  Point2D operator +(Vector2D offset) => Point2D(x + offset.x, y + offset.y);

  /// Translates this point by `-offset`.
  Point2D operator -(Vector2D offset) => Point2D(x - offset.x, y - offset.y);

  /// Euclidean distance to [other].
  double distanceTo(Point2D other) => pointDistance(this, other);

  /// Squared Euclidean distance to [other].
  double distanceSquaredTo(Point2D other) => pointDistanceSquared(this, other);

  /// Rotates this point around [center] by [radians].
  Point2D rotateAround(Point2D center, double radians) =>
      pointRotateRadians(this, center, radians);

  /// Converts this point to a [Vector2D] from the origin.
  Vector2D toVector() => Vector2D(x, y);

  /// Returns `true` if both coordinates are within [epsilon] of [other].
  bool almostEquals(Point2D other, [double epsilon = defaultMathEpsilon]) =>
      pointsAlmostEqual(this, other, epsilon);
}

/// Squared Euclidean distance between [a] and [b].
double pointDistanceSquared(Point2D a, Point2D b) {
  final dx = a.x - b.x;
  final dy = a.y - b.y;
  return dx * dx + dy * dy;
}

/// Euclidean distance between [a] and [b].
double pointDistance(Point2D a, Point2D b) =>
    math.sqrt(pointDistanceSquared(a, b));

/// Midpoint between [a] and [b].
Point2D pointCenter(Point2D a, Point2D b) =>
    Point2D((a.x + b.x) / 2.0, (a.y + b.y) / 2.0);

/// Linearly interpolates between [a] and [b] by factor [t].
Point2D pointLerp(Point2D a, Point2D b, double t) =>
    Point2D(lerpDouble(a.x, b.x, t), lerpDouble(a.y, b.y, t));

/// Translates [point] by [offset].
Point2D pointTranslate(Point2D point, Vector2D offset) =>
    Point2D(point.x + offset.x, point.y + offset.y);

/// Rotates [point] around [center] by [radians], matching Excalidraw's
/// `pointRotateRads`.
Point2D pointRotateRadians(Point2D point, Point2D center, double radians) {
  if (radians == 0) {
    return point;
  }
  final cosA = math.cos(radians);
  final sinA = math.sin(radians);
  final dx = point.x - center.x;
  final dy = point.y - center.y;
  return Point2D(
    dx * cosA - dy * sinA + center.x,
    dx * sinA + dy * cosA + center.y,
  );
}

/// Rotates [point] around [center] by [degrees].
Point2D pointRotateDegrees(Point2D point, Point2D center, double degrees) =>
    pointRotateRadians(point, center, degreesToRadians(degrees));

/// Scales [point] around [origin] by ([scaleX], [scaleY]).
Point2D pointScaleFromOrigin(
  Point2D point,
  Point2D origin,
  double scaleX, [
  double? scaleY,
]) {
  final sy = scaleY ?? scaleX;
  return Point2D(
    origin.x + (point.x - origin.x) * scaleX,
    origin.y + (point.y - origin.y) * sy,
  );
}

/// Returns `true` if [a] and [b] are within [epsilon] on both axes.
bool pointsAlmostEqual(
  Point2D a,
  Point2D b, [
  double epsilon = defaultMathEpsilon,
]) => almostEqual(a.x, b.x, epsilon) && almostEqual(a.y, b.y, epsilon);
