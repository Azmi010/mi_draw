import 'dart:math' as math;

import '../math/math.dart';
import '../model/element_enums.dart';
import '../model/excalidraw_element.dart';
import '../model/point_2d.dart';
import '../rough/excalidraw_rough_adapter.dart' show getCornerRadius;
import 'cubic_bezier.dart';
import 'line_segment.dart';

/// Precision threshold matching `@excalidraw/math` `PRECISION` (`10e-5` = `1e-4`).
const double bindingPrecision = 1e-4;

/// Returns `true` if [a] and [b] are within [tolerance] on both axes.
bool bindingPointsEqual(
  Point2D a,
  Point2D b, {
  double tolerance = bindingPrecision,
}) => (a.x - b.x).abs() < tolerance && (a.y - b.y).abs() < tolerance;

/// Returns `true` if [point] lies on the line segment `[a, b]` within
/// [threshold].
bool pointOnLineSegment(
  Point2D point,
  Point2D a,
  Point2D b, {
  double threshold = bindingPrecision,
}) {
  final d = LineSegment(a, b).distanceToPoint(point);
  return d == 0 || d < threshold;
}

/// Returns the intersection point of the infinite lines through `[a0, a1]` and
/// `[b0, b1]`, or `null` if they are parallel.
Point2D? linesIntersectAt(Point2D a0, Point2D a1, Point2D b0, Point2D b1) {
  final a1c = a1.y - a0.y;
  final b1c = a0.x - a1.x;
  final a2c = b1.y - b0.y;
  final b2c = b0.x - b1.x;
  final det = a1c * b2c - a2c * b1c;
  if (det == 0) {
    return null;
  }
  final c1 = a1c * a0.x + b1c * a0.y;
  final c2 = a2c * b0.x + b2c * b0.y;
  return Point2D((c1 * b2c - c2 * b1c) / det, (a1c * c2 - a2c * c1) / det);
}

/// Returns the intersection point of finite line segments `[a0, a1]` and
/// `[b0, b1]`, or `null` if they do not intersect.
Point2D? lineSegmentIntersectionPoints(
  Point2D a0,
  Point2D a1,
  Point2D b0,
  Point2D b1,
) {
  final candidate = linesIntersectAt(a0, a1, b0, b1);
  if (candidate == null) {
    return null;
  }
  if (!pointOnLineSegment(candidate, b0, b1) ||
      !pointOnLineSegment(candidate, a0, a1)) {
    return null;
  }
  return candidate;
}

/// Deconstructs a rectanguloid [element] into straight [sides] and rounded
/// [corners] in unrotated scene coordinates, expanded by [offset].
({List<LineSegment> sides, List<CubicBezier> corners})
deconstructRectanguloidElement(
  ExcalidrawElement element, {
  double offset = 0.0,
}) {
  final roundness = element.roundness == null
      ? 0.0
      : getCornerRadius(
          math.min(element.width, element.height),
          element.roundness!,
        );
  if (roundness <= 0) {
    final x0 = element.x - offset;
    final y0 = element.y - offset;
    final x1 = element.x + element.width + offset;
    final y1 = element.y + element.height + offset;
    return (
      sides: <LineSegment>[
        LineSegment(Point2D(x0, y0), Point2D(x1, y0)),
        LineSegment(Point2D(x1, y0), Point2D(x1, y1)),
        LineSegment(Point2D(x0, y1), Point2D(x1, y1)),
        LineSegment(Point2D(x0, y1), Point2D(x0, y0)),
      ],
      corners: const <CubicBezier>[],
    );
  }

  final c = Point2D(
    element.x + element.width / 2,
    element.y + element.height / 2,
  );
  final x0 = element.x;
  final y0 = element.y;
  final x1 = element.x + element.width;
  final y1 = element.y + element.height;

  final top0 = Point2D(x0 + roundness, y0);
  final top1 = Point2D(x1 - roundness, y0);
  final right0 = Point2D(x1, y0 + roundness);
  final right1 = Point2D(x1, y1 - roundness);
  final bot0 = Point2D(x0 + roundness, y1);
  final bot1 = Point2D(x1 - roundness, y1);
  final left0 = Point2D(x0, y1 - roundness);
  final left1 = Point2D(x0, y0 + roundness);

  Vector2D cornerOffset(double px, double py) =>
      _safeNormalized(Vector2D(px - c.x, py - c.y)) * offset;

  final offs = <Vector2D>[
    cornerOffset(x0 - offset, y0 - offset),
    cornerOffset(x1 + offset, y0 - offset),
    cornerOffset(x1 + offset, y1 + offset),
    cornerOffset(x0 - offset, y1 + offset),
  ];

  final corners = <CubicBezier>[
    CubicBezier(
      left1 + offs[0],
      Point2D(
            left1.x + (2 / 3) * (x0 - left1.x),
            left1.y + (2 / 3) * (y0 - left1.y),
          ) +
          offs[0],
      Point2D(
            top0.x + (2 / 3) * (x0 - top0.x),
            top0.y + (2 / 3) * (y0 - top0.y),
          ) +
          offs[0],
      top0 + offs[0],
    ),
    CubicBezier(
      top1 + offs[1],
      Point2D(
            top1.x + (2 / 3) * (x1 - top1.x),
            top1.y + (2 / 3) * (y0 - top1.y),
          ) +
          offs[1],
      Point2D(
            right0.x + (2 / 3) * (x1 - right0.x),
            right0.y + (2 / 3) * (y0 - right0.y),
          ) +
          offs[1],
      right0 + offs[1],
    ),
    CubicBezier(
      right1 + offs[2],
      Point2D(
            right1.x + (2 / 3) * (x1 - right1.x),
            right1.y + (2 / 3) * (y1 - right1.y),
          ) +
          offs[2],
      Point2D(
            bot1.x + (2 / 3) * (x1 - bot1.x),
            bot1.y + (2 / 3) * (y1 - bot1.y),
          ) +
          offs[2],
      bot1 + offs[2],
    ),
    CubicBezier(
      bot0 + offs[3],
      Point2D(
            bot0.x + (2 / 3) * (x0 - bot0.x),
            bot0.y + (2 / 3) * (y1 - bot0.y),
          ) +
          offs[3],
      Point2D(
            left0.x + (2 / 3) * (x0 - left0.x),
            left0.y + (2 / 3) * (y1 - left0.y),
          ) +
          offs[3],
      left0 + offs[3],
    ),
  ];

  final sides = <LineSegment>[
    LineSegment(corners[0].p3, corners[1].p0),
    LineSegment(corners[1].p3, corners[2].p0),
    LineSegment(corners[2].p3, corners[3].p0),
    LineSegment(corners[3].p3, corners[0].p0),
  ];

  return (sides: sides, corners: corners);
}

/// Deconstructs a diamond [element] into straight [sides] and rounded
/// [corners] in unrotated scene coordinates, expanded by [offset].
///
/// Preserves Excalidraw's `getDiamondPoints` `+1` floor offset for binding
/// parity.
({List<LineSegment> sides, List<CubicBezier> corners})
deconstructDiamondElement(ExcalidrawElement element, {double offset = 0.0}) {
  final topX = (element.width / 2).floorToDouble() + 1;
  const topY = 0.0;
  final rightX = element.width;
  final rightY = (element.height / 2).floorToDouble() + 1;
  final bottomX = topX;
  final bottomY = element.height;
  const leftX = 0.0;
  final leftY = rightY;

  final roundness = element.roundness;
  final vRad = roundness == null
      ? 0.0
      : getCornerRadius((topX - leftX).abs(), roundness);
  final hRad = roundness == null
      ? 0.0
      : getCornerRadius((rightY - topY).abs(), roundness);

  if (roundness == null) {
    final top = Point2D(element.x + topX, element.y + topY - offset);
    final right = Point2D(element.x + rightX + offset, element.y + rightY);
    final bottom = Point2D(element.x + bottomX, element.y + bottomY + offset);
    final left = Point2D(element.x + leftX - offset, element.y + leftY);
    return (
      sides: <LineSegment>[
        LineSegment(
          Point2D(top.x + vRad, top.y + hRad),
          Point2D(right.x - vRad, right.y - hRad),
        ),
        LineSegment(
          Point2D(right.x - vRad, right.y + hRad),
          Point2D(bottom.x + vRad, bottom.y - hRad),
        ),
        LineSegment(
          Point2D(bottom.x - vRad, bottom.y - hRad),
          Point2D(left.x + vRad, left.y + hRad),
        ),
        LineSegment(
          Point2D(left.x + vRad, left.y - hRad),
          Point2D(top.x - vRad, top.y + hRad),
        ),
      ],
      corners: const <CubicBezier>[],
    );
  }

  final c = Point2D(
    element.x + element.width / 2,
    element.y + element.height / 2,
  );
  final top = Point2D(element.x + topX, element.y + topY);
  final right = Point2D(element.x + rightX, element.y + rightY);
  final bottom = Point2D(element.x + bottomX, element.y + bottomY);
  final left = Point2D(element.x + leftX, element.y + leftY);

  final offs = <Vector2D>[
    _safeNormalized(Vector2D.fromPoints(c, right)) * offset,
    _safeNormalized(Vector2D.fromPoints(c, bottom)) * offset,
    _safeNormalized(Vector2D.fromPoints(c, left)) * offset,
    _safeNormalized(Vector2D.fromPoints(c, top)) * offset,
  ];

  final corners = <CubicBezier>[
    CubicBezier(
      Point2D(right.x - vRad, right.y - hRad) + offs[0],
      right + offs[0],
      right + offs[0],
      Point2D(right.x - vRad, right.y + hRad) + offs[0],
    ),
    CubicBezier(
      Point2D(bottom.x + vRad, bottom.y - hRad) + offs[1],
      bottom + offs[1],
      bottom + offs[1],
      Point2D(bottom.x - vRad, bottom.y - hRad) + offs[1],
    ),
    CubicBezier(
      Point2D(left.x + vRad, left.y + hRad) + offs[2],
      left + offs[2],
      left + offs[2],
      Point2D(left.x + vRad, left.y - hRad) + offs[2],
    ),
    CubicBezier(
      Point2D(top.x - vRad, top.y + hRad) + offs[3],
      top + offs[3],
      top + offs[3],
      Point2D(top.x + vRad, top.y + hRad) + offs[3],
    ),
  ];

  final sides = <LineSegment>[
    LineSegment(corners[0].p3, corners[1].p0),
    LineSegment(corners[1].p3, corners[2].p0),
    LineSegment(corners[2].p3, corners[3].p0),
    LineSegment(corners[3].p3, corners[0].p0),
  ];

  return (sides: sides, corners: corners);
}

/// Computes the Euclidean distance from [point] to an axis-aligned ellipse
/// centered at [center] with semi-axes [a] and [b], matching Excalidraw's
/// 3-iteration `ellipseDistanceFromPoint`.
double ellipseDistanceFromPoint(
  Point2D point,
  Point2D center,
  double a,
  double b,
) {
  final tx0 = point.x - center.x;
  final ty0 = point.y - center.y;
  final px = tx0.abs();
  final py = ty0.abs();
  var tx = 0.707;
  var ty = 0.707;

  for (var i = 0; i < 3; i++) {
    final x = a * tx;
    final y = b * ty;
    final ex = ((a * a - b * b) * tx * tx * tx) / a;
    final ey = ((b * b - a * a) * ty * ty * ty) / b;
    final rx = x - ex;
    final ry = y - ey;
    final qx = px - ex;
    final qy = py - ey;
    final r = math.sqrt(rx * rx + ry * ry);
    final q = math.sqrt(qx * qx + qy * qy);
    tx = clampDouble(((qx * r) / q + ex) / a, 0, 1);
    ty = clampDouble(((qy * r) / q + ey) / b, 0, 1);
    final t = math.sqrt(tx * tx + ty * ty);
    tx /= t;
    ty /= t;
  }

  final minX = a * tx * (tx0 == 0 ? 0 : (tx0 > 0 ? 1 : -1));
  final minY = b * ty * (ty0 == 0 ? 0 : (ty0 > 0 ? 1 : -1));
  return pointDistance(Point2D(tx0, ty0), Point2D(minX, minY));
}

/// Computes intersection points between the infinite line through [g] and [h]
/// and the axis-aligned ellipse centered at [center] with semi-axes [a], [b].
List<Point2D> ellipseLineIntersectionPoints(
  Point2D center,
  double a,
  double b,
  Point2D g,
  Point2D h,
) {
  final x1 = g.x - center.x;
  final y1 = g.y - center.y;
  final x2 = h.x - center.x;
  final y2 = h.y - center.y;

  final qa = math.pow(x2 - x1, 2) / (a * a) + math.pow(y2 - y1, 2) / (b * b);
  final qb = 2 * ((x1 * (x2 - x1)) / (a * a) + (y1 * (y2 - y1)) / (b * b));
  final qc = (x1 * x1) / (a * a) + (y1 * y1) / (b * b) - 1;
  final disc = qb * qb - 4 * qa * qc;
  if (disc < 0) {
    return const <Point2D>[];
  }

  final sq = math.sqrt(disc);
  final t1 = (-qb + sq) / (2 * qa);
  final t2 = (-qb - sq) / (2 * qa);
  final out = <Point2D>[];

  for (final t in <double>[t1, t2]) {
    final px = x1 + t * (x2 - x1) + center.x;
    final py = y1 + t * (y2 - y1) + center.y;
    if (!px.isNaN && !py.isNaN) {
      out.add(Point2D(px, py));
    }
  }

  if (out.length == 2 && bindingPointsEqual(out[0], out[1])) {
    return <Point2D>[out[0]];
  }
  return out;
}

/// Computes the Euclidean distance from [point] to the outline of a bindable
/// [element], matching Excalidraw's `distanceToBindableElement`.
double distanceToBindableElement(ExcalidrawElement element, Point2D point) {
  final c = Point2D(
    element.x + element.width / 2,
    element.y + element.height / 2,
  );
  final rotP = pointRotateRadians(point, c, -element.angle);

  if (element.type == ExcalidrawElementType.ellipse) {
    return ellipseDistanceFromPoint(
      rotP,
      c,
      element.width / 2,
      element.height / 2,
    );
  }

  final (:sides, :corners) = element.type == ExcalidrawElementType.diamond
      ? deconstructDiamondElement(element)
      : deconstructRectanguloidElement(element);

  var minD = double.infinity;
  for (final side in sides) {
    final d = side.distanceToPoint(rotP);
    if (d < minD) {
      minD = d;
    }
  }
  for (final corner in corners) {
    final d = curvePointDistance(corner, rotP);
    if (d < minD) {
      minD = d;
    }
  }
  return minD;
}

/// Returns intersection points between [element] (expanded by [offset]) and
/// line segment `[l0, l1]`, matching Excalidraw's
/// `intersectElementWithLineSegment`.
List<Point2D> intersectElementWithLineSegment(
  ExcalidrawElement element,
  Point2D l0,
  Point2D l1, {
  double offset = 0.0,
}) {
  final c = Point2D(
    element.x + element.width / 2,
    element.y + element.height / 2,
  );
  final rotA = pointRotateRadians(l0, c, -element.angle);
  final rotB = pointRotateRadians(l1, c, -element.angle);

  if (element.type == ExcalidrawElementType.ellipse) {
    return ellipseLineIntersectionPoints(
      c,
      element.width / 2 + offset,
      element.height / 2 + offset,
      rotA,
      rotB,
    ).map((p) => pointRotateRadians(p, c, element.angle)).toList();
  }

  final (:sides, :corners) = element.type == ExcalidrawElementType.diamond
      ? deconstructDiamondElement(element, offset: offset)
      : deconstructRectanguloidElement(element, offset: offset);

  final pts = <Point2D>[];
  for (final side in sides) {
    final hit = lineSegmentIntersectionPoints(rotA, rotB, side.a, side.b);
    if (hit != null) {
      pts.add(pointRotateRadians(hit, c, element.angle));
    }
  }
  final rotSegment = LineSegment(rotA, rotB);
  for (final corner in corners) {
    for (final hit in curveIntersectLineSegment(corner, rotSegment)) {
      pts.add(pointRotateRadians(hit, c, element.angle));
    }
  }

  final dedup = <Point2D>[];
  for (final p in pts) {
    if (!dedup.any((d) => bindingPointsEqual(p, d))) {
      dedup.add(p);
    }
  }
  return dedup;
}

Vector2D _safeNormalized(Vector2D v) {
  final len = v.length;
  if (len == 0) {
    return Vector2D.zero;
  }
  return Vector2D(v.x / len, v.y / len);
}
