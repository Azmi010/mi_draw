import 'dart:math' as math;

import '../freehand/excalidraw_freehand.dart';
import '../geometry/cubic_bezier.dart';
import '../geometry/element_bounds.dart';
import '../geometry/line_segment.dart';
import '../math/math.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import '../model/special_elements.dart';
import 'shape_hit_test.dart';

/// Computes the shortest Euclidean distance in scene coordinates from [point]
/// to the stroke centerline of linear [element] (`line` or `arrow`).
///
/// Accounts for [ExcalidrawElement.angle], multi-point segments, and
/// [ExcalidrawElement.roundness] Catmull-Rom cubic curves (for non-elbow
/// curved lines/arrows with 3+ points).
double distanceToLinearElement(ExcalidrawLinearElement element, Point2D point) {
  final local = _toPointsLocal(element, point);
  final points = element.points;
  if (points.isEmpty) {
    return math.sqrt(local.x * local.x + local.y * local.y);
  }
  if (points.length == 1) {
    return pointDistance(local, points.first);
  }

  final isElbow =
      element is ExcalidrawArrowElement && (element.elbowed ?? false);
  if (!isElbow && element.roundness != null && points.length >= 3) {
    final curves = _linearCurveSegments(points);
    var minDist = double.infinity;
    for (final curve in curves) {
      final d = curvePointDistance(curve, local);
      if (d < minDist) {
        minDist = d;
      }
    }
    return minDist;
  }

  return _distanceToPolyline(points, local);
}

/// Returns `true` if [point] (in scene coordinates) lies inside a closed
/// polygon [ExcalidrawLineElement].
///
/// Always returns `false` for [ExcalidrawArrowElement] or open lines.
bool isPointInLinearFill(ExcalidrawLinearElement element, Point2D point) {
  if (element is! ExcalidrawLineElement) {
    return false;
  }
  if (!_isClosedLine(element)) {
    return false;
  }
  final local = _toPointsLocal(element, point);
  final polygon = _linearFillPolygon(element);
  return _isPointInPolygon(local, polygon);
}

/// Hit-tests a linear [element] (`line` or `arrow`) at scene-space [point].
bool hitTestLinearElement(
  ExcalidrawLinearElement element,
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

  final tolerance = getShapeHitTestTolerance(
    element,
    threshold: threshold,
    zoom: zoom,
  );
  if (distanceToLinearElement(element, point) <= tolerance) {
    return true;
  }

  if (includeFill &&
      element is ExcalidrawLineElement &&
      _isClosedLine(element) &&
      (treatTransparentAsFilled || hasElementFill(element))) {
    return isPointInLinearFill(element, point);
  }

  return false;
}

/// Computes the shortest Euclidean distance in scene coordinates from [point]
/// to the centerline of freedraw [element].
double distanceToFreedrawElement(
  ExcalidrawFreedrawElement element,
  Point2D point,
) {
  final local = _toPointsLocal(element, point);
  final points = element.points;
  if (points.isEmpty) {
    return math.sqrt(local.x * local.x + local.y * local.y);
  }
  if (points.length == 1) {
    return pointDistance(local, points.first);
  }
  return _distanceToPolyline(points, local);
}

/// Returns `true` if [point] (in scene coordinates) lies inside a closed
/// [ExcalidrawFreedrawElement] fill region.
bool isPointInFreedrawFill(ExcalidrawFreedrawElement element, Point2D point) {
  final points = element.points;
  if (points.length < 3 || !points.first.almostEquals(points.last, 1)) {
    return false;
  }
  final local = _toPointsLocal(element, point);
  return _isPointInPolygon(local, points);
}

/// Hit-tests a freedraw [element] at scene-space [point].
///
/// Hits when [point] is within the touch tolerance of the stroke centerline,
/// lies inside the generated `perfect-freehand` ink outline, or (when filled
/// and closed) lies inside the closed stroke polygon.
bool hitTestFreedrawElement(
  ExcalidrawFreedrawElement element,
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

  final tolerance = getShapeHitTestTolerance(
    element,
    threshold: threshold,
    zoom: zoom,
  );
  if (distanceToFreedrawElement(element, point) <= tolerance) {
    return true;
  }

  final local = _toPointsLocal(element, point);
  final outline = getFreeDrawOutline(element);
  if (outline.length >= 3 && _isPointInPolygon(local, outline)) {
    return true;
  }

  if (includeFill &&
      (treatTransparentAsFilled || hasElementFill(element)) &&
      isPointInFreedrawFill(element, point)) {
    return true;
  }

  return false;
}

/// Computes the shortest Euclidean distance in scene coordinates from [point]
/// to the rotated bounding box of [element] (`0` when inside the box).
double _distanceToRotatedBox(ExcalidrawElement element, Point2D point) {
  final coords = getElementAbsoluteCoords(element);
  final unrotated = element.angle == 0
      ? point
      : pointRotateRadians(point, coords.center, -element.angle);
  final dx = (unrotated.x - coords.cx).abs() - element.width.abs() / 2.0;
  final dy = (unrotated.y - coords.cy).abs() - element.height.abs() / 2.0;
  if (dx <= 0 && dy <= 0) {
    return 0;
  }
  return math.sqrt(
    math.max(dx, 0) * math.max(dx, 0) + math.max(dy, 0) * math.max(dy, 0),
  );
}

bool _hitTestRotatedBox(
  ExcalidrawElement element,
  Point2D point, {
  double threshold = defaultHitTestThreshold,
  double? zoom,
  bool includeDeleted = false,
}) {
  if (!includeDeleted && element.isDeleted) {
    return false;
  }
  final safeThreshold = threshold < 0 ? 0.0 : threshold;
  final scaledThreshold = zoom != null && zoom > 0
      ? safeThreshold / zoom
      : safeThreshold;
  return _distanceToRotatedBox(element, point) <= scaledThreshold;
}

/// Computes the shortest Euclidean distance in scene coordinates from [point]
/// to the bounding box of text [element] (`0` when inside the box).
double distanceToTextElement(ExcalidrawTextElement element, Point2D point) =>
    _distanceToRotatedBox(element, point);

/// Returns `true` if [point] (in scene coordinates) lies inside or on the
/// rotated bounding box of text [element].
bool isPointInTextElement(ExcalidrawTextElement element, Point2D point) =>
    distanceToTextElement(element, point) <= 1e-9;

/// Hit-tests a text [element] at scene-space [point].
///
/// Clicking anywhere inside the rotated text bounding box (or within
/// `threshold / zoom` outside it) registers as a hit.
bool hitTestTextElement(
  ExcalidrawTextElement element,
  Point2D point, {
  double threshold = defaultHitTestThreshold,
  double? zoom,
  bool includeDeleted = false,
}) => _hitTestRotatedBox(
  element,
  point,
  threshold: threshold,
  zoom: zoom,
  includeDeleted: includeDeleted,
);

/// Computes the shortest Euclidean distance in scene coordinates from [point]
/// to the rotated bounding box of image [element] (`0` when inside the box).
double distanceToImageElement(ExcalidrawImageElement element, Point2D point) =>
    _distanceToRotatedBox(element, point);

/// Hit-tests an image [element] at scene-space [point].
bool hitTestImageElement(
  ExcalidrawImageElement element,
  Point2D point, {
  double threshold = defaultHitTestThreshold,
  double? zoom,
  bool includeDeleted = false,
}) => _hitTestRotatedBox(
  element,
  point,
  threshold: threshold,
  zoom: zoom,
  includeDeleted: includeDeleted,
);

/// Computes the shortest Euclidean distance in scene coordinates from [point]
/// to [element] for any supported hit-testable element (`rectangle`,
/// `ellipse`, `diamond`, `line`, `arrow`, `freedraw`, `text`, `image`).
///
/// Throws an [ArgumentError] for unsupported element types.
double distanceToElement(ExcalidrawElement element, Point2D point) {
  if (isBasicShapeElement(element)) {
    return distanceToBasicShape(element, point);
  }
  if (element is ExcalidrawLinearElement) {
    return distanceToLinearElement(element, point);
  }
  if (element is ExcalidrawFreedrawElement) {
    return distanceToFreedrawElement(element, point);
  }
  if (element is ExcalidrawTextElement) {
    return distanceToTextElement(element, point);
  }
  if (element is ExcalidrawImageElement) {
    return distanceToImageElement(element, point);
  }
  throw ArgumentError.value(
    element,
    'element',
    'Unsupported element type for distanceToElement: ${element.rawType}',
  );
}

/// Hit-tests any supported [element] (`rectangle`, `ellipse`, `diamond`,
/// `line`, `arrow`, `freedraw`, `text`, `image`) at scene-space [point].
///
/// Returns `false` for deleted elements (unless [includeDeleted] is `true`) and
/// for non-interactive/opaque element types (`embeddable`, `iframe`, etc.).
bool hitTestElement(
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
  if (isBasicShapeElement(element)) {
    return hitTestBasicShape(
      element,
      point,
      threshold: threshold,
      zoom: zoom,
      includeFill: includeFill,
      treatTransparentAsFilled: treatTransparentAsFilled,
      includeDeleted: includeDeleted,
    );
  }
  if (element is ExcalidrawLinearElement) {
    return hitTestLinearElement(
      element,
      point,
      threshold: threshold,
      zoom: zoom,
      includeFill: includeFill,
      treatTransparentAsFilled: treatTransparentAsFilled,
      includeDeleted: includeDeleted,
    );
  }
  if (element is ExcalidrawFreedrawElement) {
    return hitTestFreedrawElement(
      element,
      point,
      threshold: threshold,
      zoom: zoom,
      includeFill: includeFill,
      treatTransparentAsFilled: treatTransparentAsFilled,
      includeDeleted: includeDeleted,
    );
  }
  if (element is ExcalidrawTextElement) {
    return hitTestTextElement(
      element,
      point,
      threshold: threshold,
      zoom: zoom,
      includeDeleted: includeDeleted,
    );
  }
  if (element is ExcalidrawImageElement) {
    return hitTestImageElement(
      element,
      point,
      threshold: threshold,
      zoom: zoom,
      includeDeleted: includeDeleted,
    );
  }
  if (element is ExcalidrawFrameElement) {
    return hitTestFrameElement(
      element,
      point,
      threshold: threshold,
      zoom: zoom,
      includeDeleted: includeDeleted,
    );
  }
  return false;
}

/// Hit-tests an [ExcalidrawFrameElement] by its border or top-left name label
/// area, leaving the empty interior pass-through so child elements remain
/// selectable.
bool hitTestFrameElement(
  ExcalidrawFrameElement element,
  Point2D point, {
  double threshold = defaultHitTestThreshold,
  double? zoom,
  bool includeDeleted = false,
}) {
  if (!includeDeleted && element.isDeleted) {
    return false;
  }
  final coords = getElementAbsoluteCoords(element);
  final local = element.angle == 0
      ? point
      : pointRotateRadians(point, coords.center, -element.angle);
  final effectiveZoom = (zoom != null && zoom > 0) ? zoom : 1.0;
  final tol = math.max(threshold / effectiveZoom, 4);

  // Label strip immediately above top-left corner of the frame.
  final labelText = (element.name?.trim().isNotEmpty ?? false)
      ? element.name!.trim()
      : 'Frame';
  final labelWidth = math.max(40, labelText.length * 8.0);
  final labelHeight = 20.0 / effectiveZoom;
  final frameWidth = (coords.x2 - coords.x1).abs();
  final inLabel =
      local.x >= coords.x1 &&
      local.x <= coords.x1 + math.min(labelWidth, math.max(frameWidth, 60)) &&
      local.y >= coords.y1 - labelHeight - 6.0 / effectiveZoom &&
      local.y <= coords.y1;
  if (inLabel) {
    return true;
  }

  // Border hit-test (hollow rectangle).
  final nearLeft =
      (local.x - coords.x1).abs() <= tol &&
      local.y >= coords.y1 - tol &&
      local.y <= coords.y2 + tol;
  final nearRight =
      (local.x - coords.x2).abs() <= tol &&
      local.y >= coords.y1 - tol &&
      local.y <= coords.y2 + tol;
  final nearTop =
      (local.y - coords.y1).abs() <= tol &&
      local.x >= coords.x1 - tol &&
      local.x <= coords.x2 + tol;
  final nearBottom =
      (local.y - coords.y2).abs() <= tol &&
      local.x >= coords.x1 - tol &&
      local.x <= coords.x2 + tol;
  return nearLeft || nearRight || nearTop || nearBottom;
}

/// Returns the topmost element in [elements] (iterating in reverse z-order)
/// that hits [point], or `null` if none hit.
ExcalidrawElement? hitTestElements(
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
    if (hitTestElement(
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

/// Unrotates [point] around [element]'s center and translates into
/// `(element.x, element.y)`-relative coordinates matching `element.points`.
Point2D _toPointsLocal(ExcalidrawElement element, Point2D point) {
  final coords = getElementAbsoluteCoords(element);
  final unrotated = element.angle == 0
      ? point
      : pointRotateRadians(point, coords.center, -element.angle);
  return Point2D(unrotated.x - element.x, unrotated.y - element.y);
}

double _distanceToPolyline(List<Point2D> points, Point2D local) {
  var minDist = double.infinity;
  for (var i = 0; i < points.length - 1; i++) {
    final d = LineSegment(points[i], points[i + 1]).distanceToPoint(local);
    if (d < minDist) {
      minDist = d;
    }
  }
  return minDist;
}

List<CubicBezier> _linearCurveSegments(List<Point2D> points) {
  final ps = <Point2D>[points.first, ...points, points.last];
  final curves = <CubicBezier>[];
  for (var i = 1; i + 2 < ps.length; i++) {
    final p0 = ps[i];
    final p3 = ps[i + 1];
    final p1 = Point2D(
      p0.x + (ps[i + 1].x - ps[i - 1].x) / 6.0,
      p0.y + (ps[i + 1].y - ps[i - 1].y) / 6.0,
    );
    final p2 = Point2D(
      p3.x + (ps[i].x - ps[i + 2].x) / 6.0,
      p3.y + (ps[i].y - ps[i + 2].y) / 6.0,
    );
    curves.add(CubicBezier(p0, p1, p2, p3));
  }
  return curves;
}

bool _isClosedLine(ExcalidrawLineElement element) {
  if (element.points.length < 3) {
    return false;
  }
  if (element.polygon == true) {
    return true;
  }
  return element.points.first.almostEquals(element.points.last, 1e-3);
}

List<Point2D> _linearFillPolygon(ExcalidrawLineElement element) {
  if (element.roundness == null) {
    return element.points;
  }
  final curves = _linearCurveSegments(element.points);
  if (curves.isEmpty) {
    return element.points;
  }
  const samplesPerCurve = 12;
  final sampled = <Point2D>[curves.first.p0];
  for (final curve in curves) {
    for (var step = 1; step <= samplesPerCurve; step++) {
      sampled.add(curve.evaluate(step / samplesPerCurve));
    }
  }
  return sampled;
}

bool _isPointInPolygon(Point2D point, List<Point2D> polygon) {
  if (polygon.length < 3) {
    return false;
  }
  var inside = false;
  for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    final xi = polygon[i].x;
    final yi = polygon[i].y;
    final xj = polygon[j].x;
    final yj = polygon[j].y;

    final intersects =
        ((yi > point.y) != (yj > point.y)) &&
        (point.x < (xj - xi) * (point.y - yi) / (yj - yi) + xi);
    if (intersects) {
      inside = !inside;
    }
  }
  return inside;
}
