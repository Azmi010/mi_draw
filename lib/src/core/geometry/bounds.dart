// Bounds and ElementAbsoluteCoords are immutable (const classes with final fields).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'dart:math' as math;

import '../math/math.dart';
import '../model/point_2d.dart';

/// Immutable axis-aligned bounding box `[minX, minY, maxX, maxY]`.
class Bounds {
  /// Creates a [Bounds] from corner coordinates.
  const Bounds(this.minX, this.minY, this.maxX, this.maxY);

  /// Creates a [Bounds] from top-left `(left, top)` and `(width, height)`.
  factory Bounds.fromLTWH(
    double left,
    double top,
    double width,
    double height,
  ) {
    final right = left + width;
    final bottom = top + height;
    return Bounds(
      math.min(left, right),
      math.min(top, bottom),
      math.max(left, right),
      math.max(top, bottom),
    );
  }

  /// Computes the tightest axis-aligned [Bounds] containing all [points].
  ///
  /// Returns [Bounds.zero] if [points] is empty.
  factory Bounds.fromPoints(Iterable<Point2D> points) {
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    var hasPoints = false;

    for (final p in points) {
      hasPoints = true;
      if (p.x < minX) minX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.x > maxX) maxX = p.x;
      if (p.y > maxY) maxY = p.y;
    }

    if (!hasPoints) {
      return Bounds.zero;
    }
    return Bounds(minX, minY, maxX, maxY);
  }

  /// Computes the union of all [boundsList], or [Bounds.zero] if empty.
  factory Bounds.unionAll(Iterable<Bounds> boundsList) {
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    var hasAny = false;

    for (final b in boundsList) {
      hasAny = true;
      if (b.minX < minX) minX = b.minX;
      if (b.minY < minY) minY = b.minY;
      if (b.maxX > maxX) maxX = b.maxX;
      if (b.maxY > maxY) maxY = b.maxY;
    }

    if (!hasAny) {
      return Bounds.zero;
    }
    return Bounds(minX, minY, maxX, maxY);
  }

  /// Zero bounds `(0, 0, 0, 0)`.
  static const Bounds zero = Bounds(0, 0, 0, 0);

  /// Minimum X coordinate.
  final double minX;

  /// Minimum Y coordinate.
  final double minY;

  /// Maximum X coordinate.
  final double maxX;

  /// Maximum Y coordinate.
  final double maxY;

  /// Width (`maxX - minX`).
  double get width => maxX - minX;

  /// Height (`maxY - minY`).
  double get height => maxY - minY;

  /// Center point of the bounding box.
  Point2D get center => Point2D((minX + maxX) / 2.0, (minY + maxY) / 2.0);

  /// Top-left corner `(minX, minY)`.
  Point2D get topLeft => Point2D(minX, minY);

  /// Bottom-right corner `(maxX, maxY)`.
  Point2D get bottomRight => Point2D(maxX, maxY);

  /// Whether this bounding box has zero or negative area.
  bool get isEmpty => width <= 0 || height <= 0;

  /// Returns `true` if [point] lies inside or on the boundary of this box.
  bool containsPoint(Point2D point) =>
      point.x >= minX && point.x <= maxX && point.y >= minY && point.y <= maxY;

  /// Returns `true` if this box overlaps or touches [other].
  bool intersects(Bounds other) =>
      minX <= other.maxX &&
      maxX >= other.minX &&
      minY <= other.maxY &&
      maxY >= other.minY;

  /// Returns the smallest [Bounds] containing both `this` and [other].
  Bounds union(Bounds other) => Bounds(
    math.min(minX, other.minX),
    math.min(minY, other.minY),
    math.max(maxX, other.maxX),
    math.max(maxY, other.maxY),
  );

  /// Expands all four sides outward by [delta] (or shrinks if negative).
  Bounds expand(double delta) =>
      Bounds(minX - delta, minY - delta, maxX + delta, maxY + delta);

  /// Translates this bounding box by `(dx, dy)`.
  Bounds translate(double dx, double dy) =>
      Bounds(minX + dx, minY + dy, maxX + dx, maxY + dy);

  /// Returns `[minX, minY, maxX, maxY]`.
  List<double> toList() => <double>[minX, minY, maxX, maxY];

  /// Returns `true` if all four coordinates are within [epsilon] of [other].
  bool almostEquals(Bounds other, [double epsilon = defaultMathEpsilon]) =>
      almostEqual(minX, other.minX, epsilon) &&
      almostEqual(minY, other.minY, epsilon) &&
      almostEqual(maxX, other.maxX, epsilon) &&
      almostEqual(maxY, other.maxY, epsilon);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Bounds &&
          other.minX == minX &&
          other.minY == minY &&
          other.maxX == maxX &&
          other.maxY == maxY);

  @override
  int get hashCode => Object.hash(minX, minY, maxX, maxY);

  @override
  String toString() => 'Bounds($minX, $minY, $maxX, $maxY)';
}

/// Unrotated element coordinates `[x1, y1, x2, y2, cx, cy]` in scene space,
/// matching Excalidraw's `getElementAbsoluteCoords`.
class ElementAbsoluteCoords {
  /// Creates an [ElementAbsoluteCoords] tuple.
  const ElementAbsoluteCoords({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    required this.cx,
    required this.cy,
  });

  /// Left X (may exceed [x2] if element has negative width).
  final double x1;

  /// Top Y (may exceed [y2] if element has negative height).
  final double y1;

  /// Right X.
  final double x2;

  /// Bottom Y.
  final double y2;

  /// Center X (`(x1 + x2) / 2`).
  final double cx;

  /// Center Y (`(y1 + y2) / 2`).
  final double cy;

  /// Center point `(cx, cy)`.
  Point2D get center => Point2D(cx, cy);

  /// Converts to an axis-aligned [Bounds] with normalized min/max.
  Bounds toBounds() => Bounds(
    math.min(x1, x2),
    math.min(y1, y2),
    math.max(x1, x2),
    math.max(y1, y2),
  );

  /// Returns `[x1, y1, x2, y2, cx, cy]`.
  List<double> toList() => <double>[x1, y1, x2, y2, cx, cy];

  /// Returns `true` if all six coordinates are within [epsilon] of [other].
  bool almostEquals(
    ElementAbsoluteCoords other, [
    double epsilon = defaultMathEpsilon,
  ]) =>
      almostEqual(x1, other.x1, epsilon) &&
      almostEqual(y1, other.y1, epsilon) &&
      almostEqual(x2, other.x2, epsilon) &&
      almostEqual(y2, other.y2, epsilon) &&
      almostEqual(cx, other.cx, epsilon) &&
      almostEqual(cy, other.cy, epsilon);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ElementAbsoluteCoords &&
          other.x1 == x1 &&
          other.y1 == y1 &&
          other.x2 == x2 &&
          other.y2 == y2 &&
          other.cx == cx &&
          other.cy == cy);

  @override
  int get hashCode => Object.hash(x1, y1, x2, y2, cx, cy);

  @override
  String toString() => 'ElementAbsoluteCoords($x1, $y1, $x2, $y2, $cx, $cy)';
}
