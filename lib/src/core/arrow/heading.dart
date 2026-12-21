import 'dart:math' as math;

import '../binding/binding_model.dart';
import '../geometry/bounds.dart';
import '../math/math.dart';
import '../model/element_enums.dart';
import '../model/excalidraw_element.dart';
import '../model/point_2d.dart';

/// Multiplier used to expand element AABB search cones when determining exit
/// heading, matching Excalidraw's `SEARCH_CONE_MULTIPLIER`.
const double searchConeMultiplier = 2;

/// Computes the cardinal heading from origin [o] toward point [p].
BindingHeading headingForPoint(Point2D p, Point2D o) =>
    vectorToBindingHeading(Vector2D.fromPoints(o, p));

/// Returns the opposite cardinal [BindingHeading].
BindingHeading flipHeading(BindingHeading heading) => heading.flipped;

/// Computes the outward cardinal heading for a diamond edge from [a] to [b].
///
/// Preserves Excalidraw `v0.18.1` `headingForDiamond` degree range semantics
/// (including negative degrees from `atan2`).
BindingHeading headingForDiamond(Point2D a, Point2D b) {
  final deg = math.atan2(b.y - a.y, b.x - a.x) * 180 / math.pi;
  if (deg >= 315 || deg < 45) {
    return BindingHeading.up;
  }
  if (deg >= 45 && deg < 135) {
    return BindingHeading.right;
  }
  if (deg >= 135 && deg < 225) {
    return BindingHeading.down;
  }
  return BindingHeading.left;
}

/// Returns `true` if [p] lies inside (or on the boundary of) triangle
/// `(t0, t1, t2)`.
bool triangleIncludesPoint(Point2D t0, Point2D t1, Point2D t2, Point2D p) {
  double sign(Point2D p1, Point2D p2, Point2D p3) =>
      (p1.x - p3.x) * (p2.y - p3.y) - (p2.x - p3.x) * (p1.y - p3.y);
  final d1 = sign(p, t0, t1);
  final d2 = sign(p, t1, t2);
  final d3 = sign(p, t2, t0);
  final hasNeg = d1 < 0 || d2 < 0 || d3 < 0;
  final hasPos = d1 > 0 || d2 > 0 || d3 > 0;
  return !(hasNeg && hasPos);
}

/// Returns the axis-aligned bounding box of [element] rotated by its `angle`,
/// optionally expanded by `[top, right, bottom, left]` [padding].
Bounds elementAabbForElbow(ExcalidrawElement element, [List<double>? padding]) {
  final minX = element.x;
  final minY = element.y;
  final maxX = element.x + element.width;
  final maxY = element.y + element.height;
  final center = Point2D(
    element.x + element.width / 2,
    element.y + element.height / 2,
  );
  final tl = pointRotateRadians(Point2D(minX, minY), center, element.angle);
  final tr = pointRotateRadians(Point2D(maxX, minY), center, element.angle);
  final br = pointRotateRadians(Point2D(maxX, maxY), center, element.angle);
  final bl = pointRotateRadians(Point2D(minX, maxY), center, element.angle);
  final bMinX = math.min(math.min(tl.x, tr.x), math.min(br.x, bl.x));
  final bMinY = math.min(math.min(tl.y, tr.y), math.min(br.y, bl.y));
  final bMaxX = math.max(math.max(tl.x, tr.x), math.max(br.x, bl.x));
  final bMaxY = math.max(math.max(tl.y, tr.y), math.max(br.y, bl.y));
  if (padding != null) {
    return Bounds(
      bMinX - padding[3],
      bMinY - padding[0],
      bMaxX + padding[1],
      bMaxY + padding[2],
    );
  }
  return Bounds(bMinX, bMinY, bMaxX, bMaxY);
}

/// Determines the cardinal exit heading for an endpoint [p] bound to [element]
/// with padded [aabb], matching Excalidraw's `headingForPointFromElement`.
BindingHeading headingForPointFromElement(
  ExcalidrawElement element,
  Bounds aabb,
  Point2D p,
) {
  final mid = aabb.center;
  if (element.type == ExcalidrawElementType.diamond) {
    if (p.x < element.x) {
      return BindingHeading.left;
    }
    if (p.y < element.y) {
      return BindingHeading.up;
    }
    if (p.x > element.x + element.width) {
      return BindingHeading.right;
    }
    if (p.y > element.y + element.height) {
      return BindingHeading.down;
    }
    final top = pointRotateRadians(
      pointScaleFromOrigin(
        Point2D(element.x + element.width / 2, element.y),
        mid,
        searchConeMultiplier,
      ),
      mid,
      element.angle,
    );
    final right = pointRotateRadians(
      pointScaleFromOrigin(
        Point2D(element.x + element.width, element.y + element.height / 2),
        mid,
        searchConeMultiplier,
      ),
      mid,
      element.angle,
    );
    final bottom = pointRotateRadians(
      pointScaleFromOrigin(
        Point2D(element.x + element.width / 2, element.y + element.height),
        mid,
        searchConeMultiplier,
      ),
      mid,
      element.angle,
    );
    final left = pointRotateRadians(
      pointScaleFromOrigin(
        Point2D(element.x, element.y + element.height / 2),
        mid,
        searchConeMultiplier,
      ),
      mid,
      element.angle,
    );
    if (triangleIncludesPoint(top, right, mid, p)) {
      return headingForDiamond(top, right);
    }
    if (triangleIncludesPoint(right, bottom, mid, p)) {
      return headingForDiamond(right, bottom);
    }
    if (triangleIncludesPoint(bottom, left, mid, p)) {
      return headingForDiamond(bottom, left);
    }
    return headingForDiamond(left, top);
  }

  final tl = pointScaleFromOrigin(
    Point2D(aabb.minX, aabb.minY),
    mid,
    searchConeMultiplier,
  );
  final tr = pointScaleFromOrigin(
    Point2D(aabb.maxX, aabb.minY),
    mid,
    searchConeMultiplier,
  );
  final bl = pointScaleFromOrigin(
    Point2D(aabb.minX, aabb.maxY),
    mid,
    searchConeMultiplier,
  );
  final br = pointScaleFromOrigin(
    Point2D(aabb.maxX, aabb.maxY),
    mid,
    searchConeMultiplier,
  );
  if (triangleIncludesPoint(tl, tr, mid, p)) {
    return BindingHeading.up;
  }
  if (triangleIncludesPoint(tr, br, mid, p)) {
    return BindingHeading.right;
  }
  if (triangleIncludesPoint(br, bl, mid, p)) {
    return BindingHeading.down;
  }
  return BindingHeading.left;
}
