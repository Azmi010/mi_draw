import 'dart:math' as math;

import '../geometry/bindable_element_geometry.dart';
import '../geometry/bounds.dart';
import '../math/math.dart';
import '../model/element_enums.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import 'binding_model.dart';

/// Coerces any [fixedPoint] coordinate within `0.0001` of `0.5` to `0.5001` so
/// floating-point noise never flips cardinal headings across the `45°` cone
/// boundary, matching Excalidraw's `normalizeFixedPoint`.
Point2D normalizeFixedPoint(Point2D fixedPoint) {
  final x = (fixedPoint.x - 0.5).abs() < 0.0001 ? 0.5001 : fixedPoint.x;
  final y = (fixedPoint.y - 0.5).abs() < 0.0001 ? 0.5001 : fixedPoint.y;
  return Point2D(x, y);
}

/// Snaps a pointer [point] falling outside one of the 4 diagonal corner
/// quadrants of a rectanguloid [element] onto the nearest edge extension at
/// [fixedBindingDistance], matching Excalidraw's `avoidRectangularCorner`.
Point2D avoidRectangularCorner(ExcalidrawElement element, Point2D point) {
  final c = Point2D(
    element.x + element.width / 2,
    element.y + element.height / 2,
  );
  final nr = pointRotateRadians(point, c, -element.angle);

  if (nr.x < element.x && nr.y < element.y) {
    if (nr.y - element.y > -fixedBindingDistance) {
      return pointRotateRadians(
        Point2D(element.x - fixedBindingDistance, element.y),
        c,
        element.angle,
      );
    }
    return pointRotateRadians(
      Point2D(element.x, element.y - fixedBindingDistance),
      c,
      element.angle,
    );
  }
  if (nr.x < element.x && nr.y > element.y + element.height) {
    if (nr.x - element.x > -fixedBindingDistance) {
      return pointRotateRadians(
        Point2D(element.x, element.y + element.height + fixedBindingDistance),
        c,
        element.angle,
      );
    }
    return pointRotateRadians(
      Point2D(element.x - fixedBindingDistance, element.y + element.height),
      c,
      element.angle,
    );
  }
  if (nr.x > element.x + element.width && nr.y > element.y + element.height) {
    if (nr.x - element.x < element.width + fixedBindingDistance) {
      return pointRotateRadians(
        Point2D(
          element.x + element.width,
          element.y + element.height + fixedBindingDistance,
        ),
        c,
        element.angle,
      );
    }
    return pointRotateRadians(
      Point2D(
        element.x + element.width + fixedBindingDistance,
        element.y + element.height,
      ),
      c,
      element.angle,
    );
  }
  if (nr.x > element.x + element.width && nr.y < element.y) {
    if (nr.x - element.x < element.width + fixedBindingDistance) {
      return pointRotateRadians(
        Point2D(element.x + element.width, element.y - fixedBindingDistance),
        c,
        element.angle,
      );
    }
    return pointRotateRadians(
      Point2D(element.x + element.width + fixedBindingDistance, element.y),
      c,
      element.angle,
    );
  }

  return point;
}

/// Snaps [point] to the horizontal or vertical centerline of [element] at
/// [fixedBindingDistance] outside its outline when within [tolerance] of the
/// midpoint, matching Excalidraw's `snapToMid`.
Point2D snapToMid(
  ExcalidrawElement element,
  Point2D point, {
  double tolerance = 0.05,
}) {
  final c = Point2D(
    element.x + element.width / 2 - 0.1,
    element.y + element.height / 2 - 0.1,
  );
  final nr = pointRotateRadians(point, c, -element.angle);
  final vThresh = clampDouble(tolerance * element.height, 5, 80);
  final hThresh = clampDouble(tolerance * element.width, 5, 80);

  if (nr.x <= element.x + element.width / 2 &&
      nr.y > c.y - vThresh &&
      nr.y < c.y + vThresh) {
    return pointRotateRadians(
      Point2D(element.x - fixedBindingDistance, c.y),
      c,
      element.angle,
    );
  }
  if (nr.y <= element.y + element.height / 2 &&
      nr.x > c.x - hThresh &&
      nr.x < c.x + hThresh) {
    return pointRotateRadians(
      Point2D(c.x, element.y - fixedBindingDistance),
      c,
      element.angle,
    );
  }
  if (nr.x >= element.x + element.width / 2 &&
      nr.y > c.y - vThresh &&
      nr.y < c.y + vThresh) {
    return pointRotateRadians(
      Point2D(element.x + element.width + fixedBindingDistance, c.y),
      c,
      element.angle,
    );
  }
  if (nr.y >= element.y + element.height / 2 &&
      nr.x > c.x - hThresh &&
      nr.x < c.x + hThresh) {
    return pointRotateRadians(
      Point2D(c.x, element.y + element.height + fixedBindingDistance),
      c,
      element.angle,
    );
  }
  return point;
}

/// Snaps an elbow arrow endpoint onto [element]'s outline (or midpoint when
/// deep inside), matching Excalidraw's `bindPointToSnapToElementOutline`.
Point2D bindPointToSnapToElementOutline(
  ExcalidrawLinearElement arrow,
  ExcalidrawElement element, {
  required bool isStart,
  bool isDragging = false,
}) {
  final globalP = Point2D(
    arrow.x + (isStart ? arrow.points.first.x : arrow.points.last.x),
    arrow.y + (isStart ? arrow.points.first.y : arrow.points.last.y),
  );
  return snapPointToElementOutline(globalP, element, isDragging: isDragging);
}

/// Snaps a global [point] onto [element]'s outline at [fixedBindingDistance]
/// (or to the nearest cardinal face midpoint when deep inside).
Point2D snapPointToElementOutline(
  Point2D point,
  ExcalidrawElement element, {
  bool isDragging = false,
}) {
  final aabb = _rotatedElementAabb(element);
  final isRectanguloid =
      element.type != ExcalidrawElementType.diamond &&
      element.type != ExcalidrawElementType.ellipse;
  var p = isRectanguloid ? avoidRectangularCorner(element, point) : point;
  if (isDragging) {
    p = snapToMid(element, p);
  }

  final c = aabb.center;
  final dirFromCenter = Vector2D.fromPoints(c, p).normalized();
  final farEnd = c + dirFromCenter * math.max(element.width, element.height);
  final hits = intersectElementWithLineSegment(element, c, farEnd);
  final inter = hits.isNotEmpty ? hits.first : null;
  final curDist = pointDistance(p, c);
  final fullDist = math.max(pointDistance(inter ?? p, c), bindingPrecision);
  final ratio = _roundTo(curDist / fullDist, 6);

  if (ratio > 0.9) {
    if (curDist - fullDist > fixedBindingDistance ||
        (inter != null && pointDistanceSquared(p, inter) < bindingPrecision)) {
      return p;
    }
    final anchor = inter ?? c;
    final dir = Vector2D.fromPoints(anchor, p).normalized();
    return anchor +
        dir * (ratio > 1 ? fixedBindingDistance : -fixedBindingDistance);
  }

  final heading = vectorToBindingHeading(Vector2D.fromPoints(c, p));
  return switch (heading) {
    BindingHeading.up => pointRotateRadians(
      Point2D((aabb.minX + aabb.maxX) / 2 + 0.1, aabb.minY),
      c,
      element.angle,
    ),
    BindingHeading.right => pointRotateRadians(
      Point2D(aabb.maxX, (aabb.minY + aabb.maxY) / 2 + 0.1),
      c,
      element.angle,
    ),
    BindingHeading.down => pointRotateRadians(
      Point2D((aabb.minX + aabb.maxX) / 2 - 0.1, aabb.maxY),
      c,
      element.angle,
    ),
    BindingHeading.left => pointRotateRadians(
      Point2D(aabb.minX, (aabb.minY + aabb.maxY) / 2 - 0.1),
      c,
      element.angle,
    ),
  };
}

/// Computes the normalized `[0..1, 0..1]` `fixedPoint` for an elbow arrow
/// endpoint bound to [element], matching Excalidraw's
/// `calculateFixedPointForElbowArrowBinding`.
Point2D calculateFixedPointForElbowArrowBinding(
  ExcalidrawLinearElement arrow,
  ExcalidrawElement element, {
  required bool isStart,
  bool isDragging = false,
}) {
  final snapped = bindPointToSnapToElementOutline(
    arrow,
    element,
    isStart: isStart,
    isDragging: isDragging,
  );
  final mid = Point2D(
    element.x + element.width / 2,
    element.y + element.height / 2,
  );
  final nonRot = pointRotateRadians(snapped, mid, -element.angle);
  final rx = element.width == 0 ? 0.5 : (nonRot.x - element.x) / element.width;
  final ry = element.height == 0
      ? 0.5
      : (nonRot.y - element.y) / element.height;
  return normalizeFixedPoint(Point2D(rx, ry));
}

/// Computes a [PointBinding] with `fixedPoint` for an elbow arrow endpoint.
PointBinding calculateElbowFixedBinding(
  ExcalidrawLinearElement arrow,
  ExcalidrawElement element, {
  required bool isStart,
  bool isDragging = false,
}) => PointBinding(
  elementId: element.id,
  fixedPoint: calculateFixedPointForElbowArrowBinding(
    arrow,
    element,
    isStart: isStart,
    isDragging: isDragging,
  ),
);

/// Resolves a normalized [fixedPoint] on [element] back to global scene
/// coordinates, matching Excalidraw's `getGlobalFixedPointForBindableElement`.
Point2D getGlobalFixedPointForBindableElement(
  Point2D fixedPoint,
  ExcalidrawElement element,
) {
  final n = normalizeFixedPoint(fixedPoint);
  final center = Point2D(
    element.x + element.width / 2,
    element.y + element.height / 2,
  );
  return pointRotateRadians(
    Point2D(element.x + element.width * n.x, element.y + element.height * n.y),
    center,
    element.angle,
  );
}

Bounds _rotatedElementAabb(ExcalidrawElement el) {
  final minX = el.x;
  final minY = el.y;
  final maxX = el.x + el.width;
  final maxY = el.y + el.height;
  final c = Point2D(el.x + el.width / 2, el.y + el.height / 2);
  return Bounds.fromPoints(<Point2D>[
    pointRotateRadians(Point2D(minX, minY), c, el.angle),
    pointRotateRadians(Point2D(maxX, minY), c, el.angle),
    pointRotateRadians(Point2D(maxX, maxY), c, el.angle),
    pointRotateRadians(Point2D(minX, maxY), c, el.angle),
  ]);
}

double _roundTo(double value, int decimals) {
  final factor = math.pow(10, decimals);
  return (value * factor).roundToDouble() / factor;
}
