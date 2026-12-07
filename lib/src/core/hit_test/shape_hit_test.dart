import 'dart:math' as math;

import '../geometry/cubic_bezier.dart';
import '../geometry/element_bounds.dart';
import '../geometry/line_segment.dart';
import '../math/math.dart';
import '../model/excalidraw_element.dart';
import '../model/point_2d.dart';
import '../model/shape_elements.dart';
import '../rough/excalidraw_rough_adapter.dart';

/// Default touch/pointer hit-test tolerance in scene pixels at zoom `1.0`,
/// matching Excalidraw's `LINE_THRESHOLD`.
const double defaultHitTestThreshold = 10;

/// Returns whether [element] has a visible background fill (`backgroundColor`
/// is non-empty and not `'transparent'`).
bool hasElementFill(ExcalidrawElement element) =>
    element.backgroundColor.isNotEmpty &&
    element.backgroundColor != 'transparent';

/// Computes the effective hit-test stroke tolerance in scene coordinates for
/// [element] given [threshold] (in screen pixels) and optional [zoom].
///
/// Includes half of [ExcalidrawElement.strokeWidth] so tapping anywhere on the
/// rendered stroke (plus touch margin) registers as a hit.
double getShapeHitTestTolerance(
  ExcalidrawElement element, {
  double threshold = defaultHitTestThreshold,
  double? zoom,
}) {
  final safeThreshold = threshold < 0 ? 0.0 : threshold;
  final scaledThreshold = zoom != null && zoom > 0
      ? safeThreshold / zoom
      : safeThreshold;
  return scaledThreshold + math.max(0, element.strokeWidth) / 2.0;
}

/// Returns whether [element] is a basic shape supported by [hitTestBasicShape]
/// (`rectangle`, `ellipse`, or `diamond`).
bool isBasicShapeElement(ExcalidrawElement element) =>
    element is ExcalidrawRectangleElement ||
    element is ExcalidrawEllipseElement ||
    element is ExcalidrawDiamondElement;

/// Computes the shortest Euclidean distance in scene coordinates from [point]
/// to the perimeter (stroke centerline) of basic shape [element].
///
/// Accounts for [ExcalidrawElement.angle] and [ExcalidrawElement.roundness].
/// Throws an [ArgumentError] if [element] is not a basic shape.
double distanceToBasicShape(ExcalidrawElement element, Point2D point) {
  final (localPoint, halfW, halfH) = _toCenteredLocal(element, point);

  if (element is ExcalidrawRectangleElement) {
    return _distanceToRectangle(localPoint, halfW, halfH, element);
  }
  if (element is ExcalidrawEllipseElement) {
    return _distanceToEllipse(localPoint, halfW, halfH);
  }
  if (element is ExcalidrawDiamondElement) {
    return _distanceToDiamond(localPoint, halfW, halfH, element);
  }
  throw ArgumentError.value(
    element,
    'element',
    'Unsupported element type for distanceToBasicShape: ${element.rawType}',
  );
}

/// Returns `true` if [point] (in scene coordinates) lies inside or on the
/// boundary of basic shape [element]'s fill region.
///
/// Accounts for [ExcalidrawElement.angle] and [ExcalidrawElement.roundness].
/// Throws an [ArgumentError] if [element] is not a basic shape.
bool isPointInBasicShapeFill(ExcalidrawElement element, Point2D point) {
  final (localPoint, halfW, halfH) = _toCenteredLocal(element, point);

  if (element is ExcalidrawRectangleElement) {
    return _isPointInRectangle(localPoint, halfW, halfH, element);
  }
  if (element is ExcalidrawEllipseElement) {
    return _isPointInEllipse(localPoint, halfW, halfH);
  }
  if (element is ExcalidrawDiamondElement) {
    return _isPointInDiamond(localPoint, halfW, halfH, element);
  }
  throw ArgumentError.value(
    element,
    'element',
    'Unsupported element type for isPointInBasicShapeFill: ${element.rawType}',
  );
}

/// Hit-tests a basic shape [element] (`rectangle`, `ellipse`, or `diamond`)
/// at scene-space [point] with touch tolerance [threshold].
///
/// - Deleted elements (`isDeleted == true`) never hit unless
///   [includeDeleted] is `true`.
/// - A point hits the stroke when its distance to the perimeter is within
///   `getShapeHitTestTolerance(element, threshold: threshold, zoom: zoom)`.
/// - A point hits the interior fill when [includeFill] is `true`,
///   [hasElementFill] is `true` (unless [treatTransparentAsFilled] is `true`),
///   and [isPointInBasicShapeFill] returns `true`.
bool hitTestBasicShape(
  ExcalidrawElement element,
  Point2D point, {
  double threshold = defaultHitTestThreshold,
  double? zoom,
  bool includeFill = true,
  bool treatTransparentAsFilled = false,
  bool includeDeleted = false,
}) {
  if (!includeDeleted && element.isDeleted) {
    return false;
  }
  if (!isBasicShapeElement(element)) {
    return false;
  }

  final tolerance = getShapeHitTestTolerance(
    element,
    threshold: threshold,
    zoom: zoom,
  );
  if (distanceToBasicShape(element, point) <= tolerance) {
    return true;
  }

  if (includeFill && (treatTransparentAsFilled || hasElementFill(element))) {
    return isPointInBasicShapeFill(element, point);
  }

  return false;
}

/// Returns the topmost basic shape in [elements] (iterating in reverse z-order)
/// that hits [point], or `null` if none hit.
ExcalidrawElement? hitTestBasicShapes(
  Iterable<ExcalidrawElement> elements,
  Point2D point, {
  double threshold = defaultHitTestThreshold,
  double? zoom,
  bool includeFill = true,
  bool treatTransparentAsFilled = false,
  bool includeDeleted = false,
}) {
  final list = elements is List<ExcalidrawElement>
      ? elements
      : elements.toList(growable: false);
  for (var i = list.length - 1; i >= 0; i--) {
    final element = list[i];
    if (hitTestBasicShape(
      element,
      point,
      threshold: threshold,
      zoom: zoom,
      includeFill: includeFill,
      treatTransparentAsFilled: treatTransparentAsFilled,
      includeDeleted: includeDeleted,
    )) {
      return element;
    }
  }
  return null;
}

/// Transforms scene [point] into [element]'s unrotated, center-relative local
/// coordinates, returning `(localPoint, halfWidth, halfHeight)`.
(Point2D, double, double) _toCenteredLocal(
  ExcalidrawElement element,
  Point2D point,
) {
  final coords = getElementAbsoluteCoords(element);
  final unrotated = element.angle == 0
      ? point
      : pointRotateRadians(point, coords.center, -element.angle);
  final local = Point2D(unrotated.x - coords.cx, unrotated.y - coords.cy);
  final halfW = element.width.abs() / 2.0;
  final halfH = element.height.abs() / 2.0;
  return (local, halfW, halfH);
}

double _clampedRectCornerRadius(
  ExcalidrawRectangleElement element,
  double halfW,
  double halfH,
) {
  final roundness = element.roundness;
  if (roundness == null) {
    return 0;
  }
  final minDim = math.min(halfW * 2.0, halfH * 2.0);
  if (minDim <= 0) {
    return 0;
  }
  final r = getCornerRadius(minDim, roundness);
  return clampDouble(r, 0, math.min(halfW, halfH));
}

double _signedDistanceRoundedBox(
  Point2D p,
  double halfW,
  double halfH,
  double radius,
) {
  final qx = p.x.abs() - (halfW - radius);
  final qy = p.y.abs() - (halfH - radius);
  final outside = math.sqrt(
    math.max(qx, 0) * math.max(qx, 0) + math.max(qy, 0) * math.max(qy, 0),
  );
  final inside = math.min(math.max(qx, qy), 0);
  return outside + inside - radius;
}

double _distanceToRectangle(
  Point2D local,
  double halfW,
  double halfH,
  ExcalidrawRectangleElement element,
) {
  final r = _clampedRectCornerRadius(element, halfW, halfH);
  return _signedDistanceRoundedBox(local, halfW, halfH, r).abs();
}

bool _isPointInRectangle(
  Point2D local,
  double halfW,
  double halfH,
  ExcalidrawRectangleElement element,
) {
  final r = _clampedRectCornerRadius(element, halfW, halfH);
  return _signedDistanceRoundedBox(local, halfW, halfH, r) <= 1e-9;
}

bool _isPointInEllipse(Point2D local, double rx, double ry) {
  if (rx <= 0 && ry <= 0) {
    return almostZero(local.x) && almostZero(local.y);
  }
  if (rx <= 0) {
    return almostZero(local.x) && local.y.abs() <= ry + 1e-9;
  }
  if (ry <= 0) {
    return almostZero(local.y) && local.x.abs() <= rx + 1e-9;
  }
  final nx = local.x / rx;
  final ny = local.y / ry;
  return nx * nx + ny * ny <= 1.0 + 1e-9;
}

/// Exact 2D distance from [local] to the perimeter of an axis-aligned ellipse
/// centered at the origin with semi-axes [rx], [ry] (Eberly's algorithm).
double _distanceToEllipse(Point2D local, double rx, double ry) {
  if (rx <= 0 && ry <= 0) {
    return math.sqrt(local.x * local.x + local.y * local.y);
  }
  if (rx <= 0) {
    return LineSegment(Point2D(0, -ry), Point2D(0, ry)).distanceToPoint(local);
  }
  if (ry <= 0) {
    return LineSegment(Point2D(-rx, 0), Point2D(rx, 0)).distanceToPoint(local);
  }

  var x = local.x.abs();
  var y = local.y.abs();
  var a = rx;
  var b = ry;

  if (almostEqual(a, b, 1e-12)) {
    return (math.sqrt(x * x + y * y) - a).abs();
  }

  // Ensure a > b by swapping axes if necessary.
  if (a < b) {
    final tmpAxis = a;
    a = b;
    b = tmpAxis;
    final tmpCoord = x;
    x = y;
    y = tmpCoord;
  }

  if (almostZero(y, 1e-12)) {
    final cuspX = (a * a - b * b) / a;
    if (x < cuspX) {
      final closestX = (a * a * x) / (a * a - b * b);
      final ratio = closestX / a;
      final closestY = b * math.sqrt(math.max(0.0, 1.0 - ratio * ratio));
      final dx = x - closestX;
      return math.sqrt(dx * dx + closestY * closestY);
    }
    return (x - a).abs();
  }

  if (almostZero(x, 1e-12)) {
    return (y - b).abs();
  }

  final z0 = x / a;
  final z1 = y / b;
  final g = z0 * z0 + z1 * z1 - 1.0;
  if (almostZero(g, 1e-12)) {
    return 0;
  }

  final r0 = (a / b) * (a / b);
  var s0 = g < 0 ? z1 - 1.0 : 0.0;
  var s1 = g < 0 ? 0.0 : _hypot(r0 * z0, z1) - 1.0;
  var s = 0.0;

  for (var i = 0; i < 64; i++) {
    s = 0.5 * (s0 + s1);
    if (s == s0 || s == s1) {
      break;
    }
    final ratio0 = r0 * z0 / (s + r0);
    final ratio1 = z1 / (s + 1.0);
    final f = ratio0 * ratio0 + ratio1 * ratio1 - 1.0;
    if (f > 0) {
      s0 = s;
    } else if (f < 0) {
      s1 = s;
    } else {
      break;
    }
  }

  final closestX = r0 * x / (s + r0);
  final closestY = y / (s + 1.0);
  return _hypot(x - closestX, y - closestY);
}

({List<LineSegment> segments, List<CubicBezier> curves}) _diamondBoundary(
  double halfW,
  double halfH,
  ExcalidrawDiamondElement element,
) {
  final top = Point2D(0, -halfH);
  final right = Point2D(halfW, 0);
  final bottom = Point2D(0, halfH);
  final left = Point2D(-halfW, 0);

  final roundness = element.roundness;
  if (roundness == null || halfW <= 0 || halfH <= 0) {
    return (
      segments: <LineSegment>[
        LineSegment(top, right),
        LineSegment(right, bottom),
        LineSegment(bottom, left),
        LineSegment(left, top),
      ],
      curves: const <CubicBezier>[],
    );
  }

  final vRad = clampDouble(getCornerRadius(halfW, roundness), 0, halfW);
  final hRad = clampDouble(getCornerRadius(halfH, roundness), 0, halfH);

  final topRightStart = Point2D(vRad, -halfH + hRad);
  final topRightEnd = Point2D(halfW - vRad, -hRad);
  final bottomRightStart = Point2D(halfW - vRad, hRad);
  final bottomRightEnd = Point2D(vRad, halfH - hRad);
  final bottomLeftStart = Point2D(-vRad, halfH - hRad);
  final bottomLeftEnd = Point2D(-halfW + vRad, hRad);
  final topLeftStart = Point2D(-halfW + vRad, -hRad);
  final topLeftEnd = Point2D(-vRad, -halfH + hRad);

  return (
    segments: <LineSegment>[
      LineSegment(topRightStart, topRightEnd),
      LineSegment(bottomRightStart, bottomRightEnd),
      LineSegment(bottomLeftStart, bottomLeftEnd),
      LineSegment(topLeftStart, topLeftEnd),
    ],
    curves: <CubicBezier>[
      CubicBezier(topRightEnd, right, right, bottomRightStart),
      CubicBezier(bottomRightEnd, bottom, bottom, bottomLeftStart),
      CubicBezier(bottomLeftEnd, left, left, topLeftStart),
      CubicBezier(topLeftEnd, top, top, topRightStart),
    ],
  );
}

double _distanceToDiamond(
  Point2D local,
  double halfW,
  double halfH,
  ExcalidrawDiamondElement element,
) {
  if (halfW <= 0 && halfH <= 0) {
    return _hypot(local.x, local.y);
  }
  if (halfW <= 0) {
    return LineSegment(
      Point2D(0, -halfH),
      Point2D(0, halfH),
    ).distanceToPoint(local);
  }
  if (halfH <= 0) {
    return LineSegment(
      Point2D(-halfW, 0),
      Point2D(halfW, 0),
    ).distanceToPoint(local);
  }

  final boundary = _diamondBoundary(halfW, halfH, element);
  var minDist = double.infinity;
  for (final segment in boundary.segments) {
    final d = segment.distanceToPoint(local);
    if (d < minDist) {
      minDist = d;
    }
  }
  for (final curve in boundary.curves) {
    final d = curvePointDistance(curve, local);
    if (d < minDist) {
      minDist = d;
    }
  }
  return minDist;
}

bool _isPointInDiamond(
  Point2D local,
  double halfW,
  double halfH,
  ExcalidrawDiamondElement element,
) {
  if (halfW <= 0 && halfH <= 0) {
    return almostZero(local.x) && almostZero(local.y);
  }
  if (halfW <= 0) {
    return almostZero(local.x) && local.y.abs() <= halfH + 1e-9;
  }
  if (halfH <= 0) {
    return almostZero(local.y) && local.x.abs() <= halfW + 1e-9;
  }

  final nx = local.x.abs() / halfW;
  final ny = local.y.abs() / halfH;
  if (nx + ny > 1.0 + 1e-9) {
    return false;
  }

  final roundness = element.roundness;
  if (roundness == null) {
    return true;
  }

  // If the point is close to the rounded boundary, count it as inside.
  if (_distanceToDiamond(local, halfW, halfH, element) <= 1e-6) {
    return true;
  }

  // Because the rounded diamond is convex and centered at (0, 0), a point
  // inside the unrounded diamond is outside the rounded diamond iff the ray
  // from (0, 0) to `local` intersects one of the 4 corner Bezier curves.
  final boundary = _diamondBoundary(halfW, halfH, element);
  final ray = LineSegment(const Point2D(0, 0), local);
  for (final curve in boundary.curves) {
    if (curveIntersectLineSegment(curve, ray).isNotEmpty) {
      return false;
    }
  }
  return true;
}

double _hypot(double a, double b) => math.sqrt(a * a + b * b);
