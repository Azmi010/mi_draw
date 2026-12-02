import 'dart:math' as math;

import '../model/point_2d.dart';
import 'svg_path_parser.dart';

/// Converts a cardinal spline through [pointsIn] into cubic Bézier control
/// points (`[start, cp1, cp2, end, ...]`), matching `points-on-curve`.
List<Point2D> curveToBezier(
  List<Point2D> pointsIn, [
  double curveTightness = 0,
]) {
  final len = pointsIn.length;
  if (len < 3) {
    throw ArgumentError('A curve must have at least three points.');
  }
  final out = <Point2D>[];
  if (len == 3) {
    out.addAll([
      pointsIn[0],
      pointsIn[1],
      pointsIn[2],
      pointsIn[2],
    ]);
  } else {
    final points = <Point2D>[pointsIn[0], pointsIn[0]];
    for (var i = 1; i < pointsIn.length; i++) {
      points.add(pointsIn[i]);
      if (i == pointsIn.length - 1) {
        points.add(pointsIn[i]);
      }
    }
    final s = 1 - curveTightness;
    out.add(points[0]);
    for (var i = 1; (i + 2) < points.length; i++) {
      final cached = points[i];
      final b1 = Point2D(
        cached.x + (s * points[i + 1].x - s * points[i - 1].x) / 6,
        cached.y + (s * points[i + 1].y - s * points[i - 1].y) / 6,
      );
      final b2 = Point2D(
        points[i + 1].x + (s * points[i].x - s * points[i + 2].x) / 6,
        points[i + 1].y + (s * points[i].y - s * points[i + 2].y) / 6,
      );
      final b3 = points[i + 1];
      out.addAll([b1, b2, b3]);
    }
  }
  return out;
}

double _distSq(Point2D p1, Point2D p2) {
  final dx = p1.x - p2.x;
  final dy = p1.y - p2.y;
  return dx * dx + dy * dy;
}

double _dist(Point2D p1, Point2D p2) => math.sqrt(_distSq(p1, p2));

Point2D _lerpPt(Point2D a, Point2D b, double t) => Point2D(
  a.x + (b.x - a.x) * t,
  a.y + (b.y - a.y) * t,
);

double _distToSegSq(Point2D p, Point2D v, Point2D w) {
  final l2 = _distSq(v, w);
  if (l2 == 0) {
    return _distSq(p, v);
  }
  var t = ((p.x - v.x) * (w.x - v.x) + (p.y - v.y) * (w.y - v.y)) / l2;
  t = math.max(0, math.min(1, t));
  return _distSq(p, _lerpPt(v, w, t));
}

double _flatness(List<Point2D> points, int offset) {
  final p1 = points[offset];
  final p2 = points[offset + 1];
  final p3 = points[offset + 2];
  final p4 = points[offset + 3];
  var ux = 3 * p2.x - 2 * p1.x - p4.x;
  ux *= ux;
  var uy = 3 * p2.y - 2 * p1.y - p4.y;
  uy *= uy;
  var vx = 3 * p3.x - 2 * p4.x - p1.x;
  vx *= vx;
  var vy = 3 * p3.y - 2 * p4.y - p1.y;
  vy *= vy;
  if (ux < vx) {
    ux = vx;
  }
  if (uy < vy) {
    uy = vy;
  }
  return ux + uy;
}

void _pointsOnBezierSplitting(
  List<Point2D> points,
  int offset,
  double tolerance,
  List<Point2D> outPoints,
) {
  if (_flatness(points, offset) < tolerance) {
    final p0 = points[offset];
    if (outPoints.isNotEmpty) {
      if (_dist(outPoints.last, p0) > 1) {
        outPoints.add(p0);
      }
    } else {
      outPoints.add(p0);
    }
    outPoints.add(points[offset + 3]);
  } else {
    const t = 0.5;
    final p1 = points[offset];
    final p2 = points[offset + 1];
    final p3 = points[offset + 2];
    final p4 = points[offset + 3];
    final q1 = _lerpPt(p1, p2, t);
    final q2 = _lerpPt(p2, p3, t);
    final q3 = _lerpPt(p3, p4, t);
    final r1 = _lerpPt(q1, q2, t);
    final r2 = _lerpPt(q2, q3, t);
    final red = _lerpPt(r1, r2, t);
    _pointsOnBezierSplitting([p1, q1, r1, red], 0, tolerance, outPoints);
    _pointsOnBezierSplitting([red, r2, q3, p4], 0, tolerance, outPoints);
  }
}

List<Point2D> _simplifyPoints(
  List<Point2D> points,
  int start,
  int end,
  double epsilon,
  List<Point2D> outPoints,
) {
  final s = points[start];
  final e = points[end - 1];
  var maxDistSq = 0.0;
  var maxNdx = 1;
  for (var i = start + 1; i < end - 1; ++i) {
    final dSq = _distToSegSq(points[i], s, e);
    if (dSq > maxDistSq) {
      maxDistSq = dSq;
      maxNdx = i;
    }
  }
  if (math.sqrt(maxDistSq) > epsilon) {
    _simplifyPoints(points, start, maxNdx + 1, epsilon, outPoints);
    _simplifyPoints(points, maxNdx, end, epsilon, outPoints);
  } else {
    if (outPoints.isEmpty) {
      outPoints.add(s);
    }
    outPoints.add(e);
  }
  return outPoints;
}

/// Simplifies a polyline [points] using Ramer-Douglas-Peucker with [distance].
List<Point2D> simplifyPoints(List<Point2D> points, double distance) =>
    points.isEmpty
        ? const []
        : _simplifyPoints(points, 0, points.length, distance, []);

/// Samples points along cubic Bézier segments in [points] (`[start, cp1, cp2, end, ...]`).
List<Point2D> pointsOnBezierCurves(
  List<Point2D> points, [
  double tolerance = 0.15,
  double? distance,
]) {
  final newPoints = <Point2D>[];
  final numSegments = (points.length - 1) ~/ 3;
  for (var i = 0; i < numSegments; i++) {
    _pointsOnBezierSplitting(points, i * 3, tolerance, newPoints);
  }
  if (distance != null && distance > 0 && newPoints.isNotEmpty) {
    return _simplifyPoints(newPoints, 0, newPoints.length, distance, []);
  }
  return newPoints;
}

/// Samples polygon point sets from an SVG path [pathData], matching `points-on-path`.
List<List<Point2D>> pointsOnPath(
  String pathData, [
  double tolerance = 1,
  double? distance,
]) {
  final normalized = normalizeSvgPath(
    absolutizeSvgPath(parseSvgPath(pathData)),
  );
  final sets = <List<Point2D>>[];
  var currentPoints = <Point2D>[];
  var start = const Point2D(0, 0);
  var pendingCurve = <Point2D>[];

  void appendPendingCurve() {
    if (pendingCurve.length >= 4) {
      currentPoints.addAll(pointsOnBezierCurves(pendingCurve, tolerance));
    }
    pendingCurve = <Point2D>[];
  }

  void appendPendingPoints() {
    appendPendingCurve();
    if (currentPoints.isNotEmpty) {
      sets.add(currentPoints);
      currentPoints = <Point2D>[];
    }
  }

  for (final seg in normalized) {
    switch (seg.key) {
      case 'M':
        appendPendingPoints();
        start = Point2D(seg.data[0], seg.data[1]);
        currentPoints.add(start);
      case 'L':
        appendPendingCurve();
        currentPoints.add(Point2D(seg.data[0], seg.data[1]));
      case 'C':
        if (pendingCurve.isEmpty) {
          final lastPoint =
              currentPoints.isNotEmpty ? currentPoints.last : start;
          pendingCurve.add(lastPoint);
        }
        pendingCurve
          ..add(Point2D(seg.data[0], seg.data[1]))
          ..add(Point2D(seg.data[2], seg.data[3]))
          ..add(Point2D(seg.data[4], seg.data[5]));
      case 'Z':
        appendPendingCurve();
        currentPoints.add(start);
    }
  }
  appendPendingPoints();

  if (distance == null || distance == 0) {
    return sets;
  }

  final out = <List<Point2D>>[];
  for (final set in sets) {
    final simplifiedSet = simplifyPoints(set, distance);
    if (simplifiedSet.isNotEmpty) {
      out.add(simplifiedSet);
    }
  }
  return out;
}
