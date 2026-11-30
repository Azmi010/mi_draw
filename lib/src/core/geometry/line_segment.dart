// LineSegment is immutable (const class with final fields).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import '../math/math.dart';
import '../model/point_2d.dart';
import 'bounds.dart';

/// Immutable 2D line segment from [a] to [b].
class LineSegment {
  /// Creates a [LineSegment] from [a] to [b].
  const LineSegment(this.a, this.b);

  /// Start point.
  final Point2D a;

  /// End point.
  final Point2D b;

  /// Evaluates the point along this segment at parameter [t] (`0` = [a], `1` = [b]).
  Point2D evaluate(double t) => pointLerp(a, b, t);

  /// Length of the segment.
  double get length => pointDistance(a, b);

  /// Squared length of the segment.
  double get lengthSquared => pointDistanceSquared(a, b);

  /// Axis-aligned bounding box enclosing [a] and [b].
  Bounds get bounds => Bounds.fromPoints(<Point2D>[a, b]);

  /// Returns the closest point on this segment to [point].
  Point2D closestPointTo(Point2D point) {
    final abx = b.x - a.x;
    final aby = b.y - a.y;
    final lenSq = abx * abx + aby * aby;
    if (almostZero(lenSq)) {
      return a;
    }
    final apx = point.x - a.x;
    final apy = point.y - a.y;
    final t = clampDouble((apx * abx + apy * aby) / lenSq, 0, 1);
    return Point2D(a.x + t * abx, a.y + t * aby);
  }

  /// Shortest Euclidean distance from [point] to this segment.
  double distanceToPoint(Point2D point) =>
      pointDistance(point, closestPointTo(point));

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LineSegment && other.a == a && other.b == b);

  @override
  int get hashCode => Object.hash(a, b);

  @override
  String toString() => 'LineSegment($a, $b)';
}
