import 'dart:math' as math;

import '../math/math.dart';
import '../model/element_enums.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import '../model/scene.dart';
import '../model/special_elements.dart';
import 'bounds.dart';

/// Computes the unrotated [Bounds] enclosing [points].
///
/// Returns [Bounds.zero] if [points] is empty.
Bounds getBoundsFromPoints(Iterable<Point2D> points) =>
    Bounds.fromPoints(points);

/// Computes the unrotated `[x1, y1, x2, y2, cx, cy]` coordinates of [element]
/// in scene space, matching Excalidraw's `getElementAbsoluteCoords`.
///
/// Note: For linear elements (`line`, `arrow`), this currently uses `points`
/// directly; once Rough.js curve path generation (`T1.14`–`T1.15`) is added,
/// curved/rough linear elements can refine bounds from curve path ops.
ElementAbsoluteCoords getElementAbsoluteCoords(ExcalidrawElement element) {
  if (element is ExcalidrawFreedrawElement) {
    return _getPointsElementAbsoluteCoords(element, element.points);
  }
  if (element is ExcalidrawLinearElement) {
    return _getPointsElementAbsoluteCoords(element, element.points);
  }
  final x1 = element.x;
  final y1 = element.y;
  final x2 = element.x + element.width;
  final y2 = element.y + element.height;
  return ElementAbsoluteCoords(
    x1: x1,
    y1: y1,
    x2: x2,
    y2: y2,
    cx: x1 + element.width / 2.0,
    cy: y1 + element.height / 2.0,
  );
}

/// Computes the axis-aligned bounding box of [element] in scene space,
/// accounting for [ExcalidrawElement.angle], element type (diamond, ellipse,
/// freedraw, linear, rectangular), and center of rotation.
Bounds getElementBounds(ExcalidrawElement element) {
  final coords = getElementAbsoluteCoords(element);
  final center = coords.center;

  if (element is ExcalidrawFreedrawElement) {
    if (element.points.isEmpty) {
      return Bounds(element.x, element.y, element.x, element.y);
    }
    final localCenter = Point2D(coords.cx - element.x, coords.cy - element.y);
    final rotated = element.points.map(
      (p) => pointRotateRadians(p, localCenter, element.angle),
    );
    return Bounds.fromPoints(rotated).translate(element.x, element.y);
  }

  if (element is ExcalidrawLinearElement) {
    if (element.points.isEmpty) {
      return Bounds(element.x, element.y, element.x, element.y);
    }
    if (element.points.length == 1) {
      final p0 = element.points.first;
      final rotated = pointRotateRadians(
        Point2D(element.x + p0.x, element.y + p0.y),
        center,
        element.angle,
      );
      return Bounds(rotated.x, rotated.y, rotated.x, rotated.y);
    }
    final rotated = element.points.map(
      (p) => pointRotateRadians(
        Point2D(element.x + p.x, element.y + p.y),
        center,
        element.angle,
      ),
    );
    return Bounds.fromPoints(rotated);
  }

  if (element.type == ExcalidrawElementType.diamond) {
    return Bounds.fromPoints(<Point2D>[
      pointRotateRadians(Point2D(coords.cx, coords.y1), center, element.angle),
      pointRotateRadians(Point2D(coords.cx, coords.y2), center, element.angle),
      pointRotateRadians(Point2D(coords.x1, coords.cy), center, element.angle),
      pointRotateRadians(Point2D(coords.x2, coords.cy), center, element.angle),
    ]);
  }

  if (element.type == ExcalidrawElementType.ellipse) {
    final w = (coords.x2 - coords.x1) / 2.0;
    final h = (coords.y2 - coords.y1) / 2.0;
    final cosA = math.cos(element.angle);
    final sinA = math.sin(element.angle);
    final ww = _hypot(w * cosA, h * sinA);
    final hh = _hypot(h * cosA, w * sinA);
    return Bounds(
      coords.cx - ww,
      coords.cy - hh,
      coords.cx + ww,
      coords.cy + hh,
    );
  }

  if (element.angle == 0) {
    return coords.toBounds();
  }

  return Bounds.fromPoints(<Point2D>[
    pointRotateRadians(Point2D(coords.x1, coords.y1), center, element.angle),
    pointRotateRadians(Point2D(coords.x1, coords.y2), center, element.angle),
    pointRotateRadians(Point2D(coords.x2, coords.y2), center, element.angle),
    pointRotateRadians(Point2D(coords.x2, coords.y1), center, element.angle),
  ]);
}

/// Computes the combined bounding box across [elements].
///
/// By default, deleted elements (`isDeleted == true`) are excluded, matching
/// Excalidraw's scene bounds behavior. Returns [Bounds.zero] if no elements
/// match.
Bounds getCommonBounds(
  Iterable<ExcalidrawElement> elements, {
  bool includeDeleted = false,
}) {
  final filtered = includeDeleted
      ? elements
      : elements.where((element) => !element.isDeleted);
  return Bounds.unionAll(filtered.map(getElementBounds));
}

/// Computes the combined bounding box of all non-deleted elements in [scene].
Bounds getSceneBounds(Scene scene, {bool includeDeleted = false}) =>
    getCommonBounds(scene.elements, includeDeleted: includeDeleted);

ElementAbsoluteCoords _getPointsElementAbsoluteCoords(
  ExcalidrawElement element,
  List<Point2D> points,
) {
  if (points.isEmpty) {
    return ElementAbsoluteCoords(
      x1: element.x,
      y1: element.y,
      x2: element.x,
      y2: element.y,
      cx: element.x,
      cy: element.y,
    );
  }
  final localBounds = Bounds.fromPoints(points);
  final x1 = localBounds.minX + element.x;
  final y1 = localBounds.minY + element.y;
  final x2 = localBounds.maxX + element.x;
  final y2 = localBounds.maxY + element.y;
  return ElementAbsoluteCoords(
    x1: x1,
    y1: y1,
    x2: x2,
    y2: y2,
    cx: (x1 + x2) / 2.0,
    cy: (y1 + y2) / 2.0,
  );
}

double _hypot(double a, double b) => math.sqrt(a * a + b * b);
