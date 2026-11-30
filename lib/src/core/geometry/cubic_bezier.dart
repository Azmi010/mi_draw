// CubicBezier is immutable (const class with final fields).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'dart:math' as math;

import '../math/math.dart';
import '../model/point_2d.dart';
import 'bounds.dart';
import 'line_segment.dart';

/// Immutable cubic Bezier curve defined by endpoints [p0], [p3] and control
/// points [p1], [p2].
class CubicBezier {
  /// Creates a [CubicBezier] curve.
  const CubicBezier(this.p0, this.p1, this.p2, this.p3);

  /// Start point (`t = 0`).
  final Point2D p0;

  /// First control point.
  final Point2D p1;

  /// Second control point.
  final Point2D p2;

  /// End point (`t = 1`).
  final Point2D p3;

  /// Evaluates the curve at parameter [t] in `[0, 1]`.
  Point2D evaluate(double t) {
    final u = 1.0 - t;
    final uu = u * u;
    final tt = t * t;
    final uuu = uu * u;
    final uut3 = 3.0 * uu * t;
    final utt3 = 3.0 * u * tt;
    final ttt = tt * t;

    return Point2D(
      uuu * p0.x + uut3 * p1.x + utt3 * p2.x + ttt * p3.x,
      uuu * p0.y + uut3 * p1.y + utt3 * p2.y + ttt * p3.y,
    );
  }

  /// Evaluates the first derivative `B'(t)` as a [Vector2D].
  Vector2D derivative(double t) {
    final u = 1.0 - t;
    final uu3 = 3.0 * u * u;
    final ut6 = 6.0 * u * t;
    final tt3 = 3.0 * t * t;

    return Vector2D(
      uu3 * (p1.x - p0.x) + ut6 * (p2.x - p1.x) + tt3 * (p3.x - p2.x),
      uu3 * (p1.y - p0.y) + ut6 * (p2.y - p1.y) + tt3 * (p3.y - p2.y),
    );
  }

  /// Loose axis-aligned bounding box of the four control points.
  Bounds get controlBounds => Bounds.fromPoints(<Point2D>[p0, p1, p2, p3]);

  /// Exact tight axis-aligned bounding box of the curve for `t in [0, 1]`.
  Bounds get exactBounds {
    var minX = math.min(p0.x, p3.x);
    var maxX = math.max(p0.x, p3.x);
    for (final x in _solveAxisExtrema(p0.x, p1.x, p2.x, p3.x)) {
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
    }

    var minY = math.min(p0.y, p3.y);
    var maxY = math.max(p0.y, p3.y);
    for (final y in _solveAxisExtrema(p0.y, p1.y, p2.y, p3.y)) {
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }

    return Bounds(minX, minY, maxX, maxY);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CubicBezier &&
          other.p0 == p0 &&
          other.p1 == p1 &&
          other.p2 == p2 &&
          other.p3 == p3);

  @override
  int get hashCode => Object.hash(p0, p1, p2, p3);

  @override
  String toString() => 'CubicBezier($p0, $p1, $p2, $p3)';
}

/// Evaluates a quadratic Bezier curve `(p0, p1, p2)` at [t].
Point2D quadraticBezierPoint(Point2D p0, Point2D p1, Point2D p2, double t) {
  final u = 1.0 - t;
  return Point2D(
    u * u * p0.x + 2.0 * u * t * p1.x + t * t * p2.x,
    u * u * p0.y + 2.0 * u * t * p1.y + t * t * p2.y,
  );
}

/// Finds the closest point on [curve] to [point], matching Excalidraw's
/// `curveClosestPoint`.
///
/// Uses coarse sampling (`30` steps) followed by ternary/bisection refinement
/// down to [tolerance].
Point2D? curveClosestPoint(
  CubicBezier curve,
  Point2D point, {
  double tolerance = 1e-3,
}) {
  const maxSteps = 30;
  var closestStep = 0;
  var minDist = double.infinity;

  for (var step = 0; step < maxSteps; step++) {
    final d = pointDistance(point, curve.evaluate(step / maxSteps));
    if (d < minDist) {
      minDist = d;
      closestStep = step;
    }
  }

  var m = math.max((closestStep - 1) / maxSteps, 0);
  var n = math.min((closestStep + 1) / maxSteps, 1);
  double? k;

  while (n - m > tolerance) {
    k = (n + m) / 2.0;
    final dLeft = pointDistance(point, curve.evaluate(k - tolerance));
    final dRight = pointDistance(point, curve.evaluate(k + tolerance));
    if (dLeft < dRight) {
      n = k;
    } else {
      m = k;
    }
  }

  if (k == null) {
    return null;
  }
  return curve.evaluate(k);
}

/// Returns the shortest distance between [point] and [curve], matching
/// Excalidraw's `curvePointDistance`.
double curvePointDistance(
  CubicBezier curve,
  Point2D point, {
  double tolerance = 1e-3,
}) {
  final closest = curveClosestPoint(curve, point, tolerance: tolerance);
  if (closest == null) {
    return 0;
  }
  return pointDistance(point, closest);
}

/// Computes the intersection point between a [CubicBezier] and a [LineSegment],
/// matching Excalidraw's `curveIntersectLineSegment`.
///
/// Returns an empty list if no intersection exists within `t in [0, 1]` and
/// `s in [0, 1]`.
List<Point2D> curveIntersectLineSegment(
  CubicBezier curve,
  LineSegment segment,
) {
  if (!_boundsIntersectsSegment(curve.controlBounds, segment)) {
    return const <Point2D>[];
  }

  Point2D? calculate(double t0, double s0) {
    final solution = _solveNewton2D(
      (t, s) {
        final bp = curve.evaluate(t);
        final lp = segment.evaluate(s);
        return (bp.x - lp.x, bp.y - lp.y);
      },
      t0,
      s0,
    );
    if (solution == null) {
      return null;
    }
    final (t, s) = solution;
    if (t < 0 || t > 1 || s < 0 || s > 1) {
      return null;
    }
    return curve.evaluate(t);
  }

  for (final (t0, s0) in const <(double, double)>[
    (0.5, 0),
    (0.2, 0),
    (0.8, 0),
  ]) {
    final hit = calculate(t0, s0);
    if (hit != null) {
      return <Point2D>[hit];
    }
  }
  return const <Point2D>[];
}

List<double> _solveAxisExtrema(double p0, double p1, double p2, double p3) {
  final i = 3.0 * p1 - 3.0 * p0;
  final j = 3.0 * p2 - 6.0 * p1 + 3.0 * p0;
  final k = 3.0 * p3 - 9.0 * p2 + 9.0 * p1 - 3.0 * p0;

  final solutions = <double>[];

  double evalAt(double t) {
    final u = 1.0 - t;
    return u * u * u * p0 +
        3.0 * u * u * t * p1 +
        3.0 * u * t * t * p2 +
        t * t * t * p3;
  }

  if (almostZero(k, 1e-12)) {
    if (!almostZero(j, 1e-12)) {
      final t = -i / (2.0 * j);
      if (t > 0 && t < 1) {
        solutions.add(evalAt(t));
      }
    }
    return solutions;
  }

  // Derivative: k * t^2 + j * t + i = 0 -> wait:
  // B(t) = (1-t)^3 p0 + 3(1-t)^2 t p1 + 3(1-t) t^2 p2 + t^3 p3
  // B'(t) = 3(1-t)^2 (p1-p0) + 6(1-t)t (p2-p1) + 3t^2 (p3-p2)
  //       = k * t^2 + 2 * j_half * t + i  (where j = 2 * j_half? Wait: let's check!)
  // Actually:
  // B'(t) = (3p3 - 9p2 + 9p1 - 3p0) t^2 + (6p2 - 12p1 + 6p0) t + (3p1 - 3p0)
  // Notice 6p2 - 12p1 + 6p0 = 2 * j! So B'(t) = k * t^2 + (2*j) * t + i!
  final b = 2.0 * j;
  final discriminant = b * b - 4.0 * k * i;
  if (discriminant < 0) {
    return solutions;
  }
  final sqrtD = math.sqrt(discriminant);
  final t1 = (-b + sqrtD) / (2.0 * k);
  final t2 = (-b - sqrtD) / (2.0 * k);
  if (t1 > 0 && t1 < 1) {
    solutions.add(evalAt(t1));
  }
  if (t2 > 0 && t2 < 1 && !almostEqual(t1, t2, 1e-12)) {
    solutions.add(evalAt(t2));
  }
  return solutions;
}

bool _boundsIntersectsSegment(Bounds bounds, LineSegment segment) {
  final dx = segment.b.x - segment.a.x;
  final dy = segment.b.y - segment.a.y;
  var tMin = 0.0;
  var tMax = 1.0;

  bool clip(double p, double q) {
    if (p == 0) {
      return q >= 0;
    }
    final r = q / p;
    if (p < 0) {
      if (r > tMax) return false;
      if (r > tMin) tMin = r;
    } else {
      if (r < tMin) return false;
      if (r < tMax) tMax = r;
    }
    return true;
  }

  return clip(-dx, segment.a.x - bounds.minX) &&
      clip(dx, bounds.maxX - segment.a.x) &&
      clip(-dy, segment.a.y - bounds.minY) &&
      clip(dy, bounds.maxY - segment.a.y) &&
      tMin <= tMax;
}

(double, double)? _solveNewton2D(
  (double, double) Function(double t, double s) f,
  double t0,
  double s0, {
  double tolerance = 1e-3,
  int iterLimit = 10,
}) {
  const delta = 1e-6;
  var t = t0;
  var s = s0;
  var error = double.infinity;
  var iter = 0;

  while (error >= tolerance) {
    if (iter >= iterLimit) {
      return null;
    }

    final (y0, y1) = f(t, s);
    final (fpt0, fpt1) = f(t + delta, s);
    final (fmt0, fmt1) = f(t - delta, s);
    final (fps0, fps1) = f(t, s + delta);
    final (fms0, fms1) = f(t, s - delta);

    final j00 = (fpt0 - fmt0) / (2.0 * delta);
    final j01 = (fps0 - fms0) / (2.0 * delta);
    final j10 = (fpt1 - fmt1) / (2.0 * delta);
    final j11 = (fps1 - fms1) / (2.0 * delta);

    final det = j00 * j11 - j01 * j10;
    if (det == 0) {
      return null;
    }

    t += (j11 * -y0 - j01 * -y1) / det;
    s += (-j10 * -y0 + j00 * -y1) / det;

    final (errT, errS) = f(t, s);
    error = math.max(errT.abs(), errS.abs());
    iter += 1;
  }

  return (t, s);
}
