// Point2D is immutable (const class with final fields).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'json_utils.dart';

/// Immutable 2D point in scene or element-local coordinates.
class Point2D {
  /// Creates a [Point2D] with [x] and [y] coordinates.
  const Point2D(this.x, this.y);

  /// Parses a `[x, y]` JSON coordinate tuple.
  factory Point2D.fromJson(List<Object?> json) {
    final x = json.isNotEmpty ? parseJsonDouble(json[0]) : 0.0;
    final y = json.length > 1 ? parseJsonDouble(json[1]) : 0.0;
    return Point2D(x, y);
  }

  /// X coordinate.
  final double x;

  /// Y coordinate.
  final double y;

  /// Serializes this point as `[x, y]`.
  List<double> toJson() => <double>[x, y];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Point2D && other.x == x && other.y == y);

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'Point2D($x, $y)';
}
