import 'dart:math' as math;

import '../geometry/bindable_element_geometry.dart';
import '../math/math.dart';
import '../model/element_enums.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import 'binding_model.dart';
import 'target_detection.dart';

/// Computes the signed normalized `focus` offset in `[-1, 1]` for a simple
/// arrow endpoint [edgePoint] approaching [target] from [adjacentPoint],
/// matching Excalidraw's `determineFocusDistance`.
double determineFocusDistance(
  ExcalidrawElement target,
  Point2D adjacentPoint,
  Point2D edgePoint,
) {
  final center = Point2D(
    target.x + target.width / 2,
    target.y + target.height / 2,
  );
  if (bindingPointsEqual(adjacentPoint, edgePoint)) {
    return 0;
  }

  final rotA = pointRotateRadians(adjacentPoint, center, -target.angle);
  final rotB = pointRotateRadians(edgePoint, center, -target.angle);

  // Matches Excalidraw v0.18.1 `determineFocusDistance`: uses unrotated
  // `adjacentPoint` in `vectorFromPoint(rotatedB, adjacentPoint)`.
  final cross = Vector2D.fromPoints(
    adjacentPoint,
    rotB,
  ).cross(Vector2D.fromPoints(center, rotB));
  final sign = (cross == 0 ? 0 : (cross > 0 ? 1 : -1)) * -1.0;

  final dir = Vector2D.fromPoints(rotA, rotB).normalized();
  final interceptorEnd =
      rotB + dir * math.max(target.width * 2, target.height * 2);

  final axes = target.type == ExcalidrawElementType.diamond
      ? <(Point2D, Point2D)>[
          (
            Point2D(target.x + target.width / 2, target.y),
            Point2D(target.x + target.width / 2, target.y + target.height),
          ),
          (
            Point2D(target.x, target.y + target.height / 2),
            Point2D(target.x + target.width, target.y + target.height / 2),
          ),
        ]
      : <(Point2D, Point2D)>[
          (
            Point2D(target.x, target.y),
            Point2D(target.x + target.width, target.y + target.height),
          ),
          (
            Point2D(target.x + target.width, target.y),
            Point2D(target.x, target.y + target.height),
          ),
        ];

  final interceptees = target.type == ExcalidrawElementType.diamond
      ? <(Point2D, Point2D)>[
          (
            Point2D(target.x + target.width / 2, target.y - target.height),
            Point2D(target.x + target.width / 2, target.y + target.height * 2),
          ),
          (
            Point2D(target.x - target.width, target.y + target.height / 2),
            Point2D(target.x + target.width * 2, target.y + target.height / 2),
          ),
        ]
      : <(Point2D, Point2D)>[
          (
            Point2D(target.x - target.width, target.y - target.height),
            Point2D(target.x + target.width * 2, target.y + target.height * 2),
          ),
          (
            Point2D(target.x + target.width * 2, target.y - target.height),
            Point2D(target.x - target.width, target.y + target.height * 2),
          ),
        ];

  final hits = <Point2D>[];
  for (final inter in interceptees) {
    final p = lineSegmentIntersectionPoints(
      rotB,
      interceptorEnd,
      inter.$1,
      inter.$2,
    );
    if (p != null) {
      hits.add(p);
    }
  }

  hits.sort(
    (g, h) => pointDistanceSquared(
      g,
      edgePoint,
    ).compareTo(pointDistanceSquared(h, edgePoint)),
  );

  final ratios = <double>[];
  for (var idx = 0; idx < hits.length; idx++) {
    final denom = target.type == ExcalidrawElementType.diamond
        ? pointDistance(axes[idx].$1, axes[idx].$2) / 2
        : math.sqrt(
                target.width * target.width + target.height * target.height,
              ) /
              2;
    if (denom == 0) {
      continue;
    }
    ratios.add((sign * pointDistance(center, hits[idx])) / denom);
  }
  ratios.sort((g, h) => g.abs().compareTo(h.abs()));
  return ratios.isEmpty ? 0.0 : ratios.first;
}

/// Computes the [PointBinding] (`focus` and clamped `gap`) for a simple
/// (non-elbow) arrow endpoint against [target].
PointBinding calculateFocusAndGap(
  ExcalidrawLinearElement arrow,
  ExcalidrawElement target, {
  required bool isStart,
  double zoom = 1.0,
}) {
  assert(
    arrow.points.length >= 2,
    'Arrow must have at least 2 points to compute focus and gap.',
  );
  final edgeIdx = isStart ? 0 : arrow.points.length - 1;
  final adjIdx = isStart ? 1 : arrow.points.length - 2;
  final edgePt = Point2D(
    arrow.x + arrow.points[edgeIdx].x,
    arrow.y + arrow.points[edgeIdx].y,
  );
  final adjPt = Point2D(
    arrow.x + arrow.points[adjIdx].x,
    arrow.y + arrow.points[adjIdx].y,
  );

  final focus = determineFocusDistance(target, adjPt, edgePt);
  var gap = math.max<double>(1, distanceToBindableElement(target, edgePt));
  final maxGap = maxBindingGap(target, target.width, target.height, zoom: zoom);
  if (gap > maxGap) {
    gap = bindingHighlightThickness + bindingHighlightOffset;
  }
  return normalizePointBinding(
    PointBinding(elementId: target.id, focus: focus, gap: gap),
  );
}

/// Normalizes a [PointBinding] so `focus` stays finite and `gap` is non-negative.
PointBinding normalizePointBinding(PointBinding binding) {
  final focus = binding.focus.isFinite ? binding.focus : 0.0;
  final gap = binding.gap.isFinite ? math.max<double>(0, binding.gap) : 0.0;
  return PointBinding(
    elementId: binding.elementId,
    focus: focus,
    gap: gap,
    fixedPoint: binding.fixedPoint,
    unknownProperties: binding.unknownProperties,
  );
}
