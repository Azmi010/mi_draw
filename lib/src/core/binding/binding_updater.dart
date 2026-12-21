import 'dart:math' as math;

import '../arrow/elbow_router.dart';
import '../arrow/elbow_segments.dart';
import '../geometry/bindable_element_geometry.dart';
import '../geometry/bounds.dart';
import '../geometry/element_bounds.dart';
import '../math/math.dart';
import '../model/element_enums.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import 'binding_model.dart';
import 'container_text.dart';
import 'fixed_point.dart';
import 'target_detection.dart';

/// Computes the target focus point inside [target] for a simple arrow endpoint
/// approaching from [adjacentPoint], matching Excalidraw's `determineFocusPoint`.
Point2D determineFocusPoint(
  ExcalidrawElement target,
  double focus,
  Point2D adjacentPoint,
) {
  final center = Point2D(
    target.x + target.width / 2,
    target.y + target.height / 2,
  );
  if (focus == 0) {
    return center;
  }

  final raw = target.type == ExcalidrawElementType.diamond
      ? <Point2D>[
          Point2D(target.x, target.y + target.height / 2),
          Point2D(target.x + target.width / 2, target.y),
          Point2D(target.x + target.width, target.y + target.height / 2),
          Point2D(target.x + target.width / 2, target.y + target.height),
        ]
      : <Point2D>[
          Point2D(target.x, target.y),
          Point2D(target.x + target.width, target.y),
          Point2D(target.x + target.width, target.y + target.height),
          Point2D(target.x, target.y + target.height),
        ];

  final scale = focus.abs();
  final cands = raw
      .map(
        (p) => pointRotateRadians(
          center + Vector2D.fromPoints(center, p) * scale,
          center,
          target.angle,
        ),
      )
      .toList();

  double sideCross(Point2D a, Point2D b) =>
      Vector2D.fromPoints(a, adjacentPoint).cross(Vector2D.fromPoints(a, b));

  final selected = <bool>[
    sideCross(cands[0], cands[1]) > 0 &&
        (focus > 0
            ? sideCross(cands[1], cands[2]) < 0
            : sideCross(cands[3], cands[0]) < 0),
    sideCross(cands[1], cands[2]) > 0 &&
        (focus > 0
            ? sideCross(cands[2], cands[3]) < 0
            : sideCross(cands[0], cands[1]) < 0),
    sideCross(cands[2], cands[3]) > 0 &&
        (focus > 0
            ? sideCross(cands[3], cands[0]) < 0
            : sideCross(cands[1], cands[2]) < 0),
    sideCross(cands[3], cands[0]) > 0 &&
        (focus > 0
            ? sideCross(cands[0], cands[1]) < 0
            : sideCross(cands[2], cands[3]) < 0),
  ];

  if (selected[0]) {
    return focus > 0 ? cands[1] : cands[0];
  }
  if (selected[1]) {
    return focus > 0 ? cands[2] : cands[1];
  }
  if (selected[2]) {
    return focus > 0 ? cands[3] : cands[2];
  }
  return focus > 0 ? cands[0] : cands[3];
}

/// Scales an existing binding [oldGap] when [oldElement] is resized to
/// ([newWidth], [newHeight]), matching Excalidraw's
/// `maybeCalculateNewGapWhenScaling`.
double maybeCalculateNewGapWhenScaling(
  ExcalidrawElement oldElement,
  double oldGap,
  double newWidth,
  double newHeight, {
  double zoom = 1.0,
}) {
  final ratioW = oldElement.width == 0 ? 1.0 : newWidth / oldElement.width;
  final ratioH = oldElement.height == 0 ? 1.0 : newHeight / oldElement.height;
  final ratio = newWidth < newHeight ? ratioW : ratioH;
  final maxGap = maxBindingGap(oldElement, newWidth, newHeight, zoom: zoom);
  return math.max(1, math.min(maxGap, oldGap * ratio));
}

/// Resolves the updated global scene position for a bound endpoint on [arrow]
/// against its [target] element.
///
/// Handles both simple [PointBinding] (`focus`/`gap`) and elbow
/// `fixedPoint` bindings (re-snapping to the outline if non-uniform resizing
/// drifted the point away from [fixedBindingDistance]).
Point2D updateBoundPoint(
  ExcalidrawLinearElement arrow,
  bool isStart,
  PointBinding binding,
  ExcalidrawElement target,
) {
  final isElbow = arrow is ExcalidrawArrowElement && (arrow.elbowed ?? false);
  if (isElbow && binding.fixedPoint != null) {
    final global = getGlobalFixedPointForBindableElement(
      binding.fixedPoint!,
      target,
    );
    final dist = distanceToBindableElement(target, global);
    if ((dist - fixedBindingDistance).abs() > 0.01) {
      return snapPointToElementOutline(global, target);
    }
    return global;
  }

  final edgeIdx = isStart ? 0 : arrow.points.length - 1;
  final adjIdx = isStart ? 1 : arrow.points.length - 2;
  final adjPt = Point2D(
    arrow.x + arrow.points[adjIdx].x,
    arrow.y + arrow.points[adjIdx].y,
  );
  final focusPt = determineFocusPoint(target, binding.focus, adjPt);
  if (binding.gap == 0) {
    return focusPt;
  }

  final edgePt = Point2D(
    arrow.x + arrow.points[edgeIdx].x,
    arrow.y + arrow.points[edgeIdx].y,
  );
  final center = Point2D(
    target.x + target.width / 2,
    target.y + target.height / 2,
  );
  final len =
      pointDistance(adjPt, edgePt) +
      pointDistance(adjPt, center) +
      math.max(target.width, target.height) * 2;
  final endRay = adjPt + Vector2D.fromPoints(adjPt, focusPt).normalized() * len;
  final hits =
      intersectElementWithLineSegment(
        target,
        adjPt,
        endRay,
        offset: binding.gap,
      )..sort(
        (g, h) => pointDistanceSquared(
          g,
          adjPt,
        ).compareTo(pointDistanceSquared(h, adjPt)),
      );

  if (hits.length > 1) {
    return hits.first;
  }
  if (hits.length == 1) {
    return focusPt;
  }
  return edgePt;
}

/// Returns updated arrows for every arrow bound to [changedElement].
///
/// Arrows listed in [simultaneouslyUpdated] are skipped so moving a shape and
/// its attached arrow together preserves their relative geometry.
///
/// When a 2-point simple arrow is bound to two non-intersecting targets, both
/// endpoints are updated so the stationary side updates its approach angle.
Map<String, ExcalidrawArrowElement> updateBoundElements(
  ExcalidrawElement changedElement,
  List<ExcalidrawElement> elements, {
  Set<String> simultaneouslyUpdated = const <String>{},
  (double, double)? newSize,
  double zoom = 1.0,
}) {
  final boundRefs = changedElement.boundElements;
  if (boundRefs == null || boundRefs.isEmpty) {
    return const <String, ExcalidrawArrowElement>{};
  }

  final byId = <String, ExcalidrawElement>{
    for (final element in elements) element.id: element,
  };
  final updatedArrows = <String, ExcalidrawArrowElement>{};

  for (final ref in boundRefs) {
    if (ref.boundType != BoundElementType.arrow) {
      continue;
    }
    if (simultaneouslyUpdated.contains(ref.id)) {
      continue;
    }
    final arrow = byId[ref.id];
    if (arrow is! ExcalidrawArrowElement ||
        arrow.isDeleted ||
        arrow.points.length < 2) {
      continue;
    }

    final startBinding = arrow.startBinding;
    final endBinding = arrow.endBinding;
    final startTarget = startBinding == null
        ? null
        : byId[startBinding.elementId];
    final endTarget = endBinding == null ? null : byId[endBinding.elementId];

    final isStartBoundToChanged = startBinding?.elementId == changedElement.id;
    final isEndBoundToChanged = endBinding?.elementId == changedElement.id;
    if (!isStartBoundToChanged && !isEndBoundToChanged) {
      continue;
    }

    final isTwoPointSimple =
        !(arrow.elbowed ?? false) &&
        arrow.points.length == 2 &&
        startTarget != null &&
        endTarget != null &&
        startTarget.id != endTarget.id;

    final bothNonIntersecting =
        isTwoPointSimple && !_doElementsBoundsIntersect(startTarget, endTarget);

    final shouldUpdateStart =
        startTarget != null && (isStartBoundToChanged || bothNonIntersecting);
    final shouldUpdateEnd =
        endTarget != null && (isEndBoundToChanged || bothNonIntersecting);

    var effectiveStartBinding = startBinding;
    var effectiveEndBinding = endBinding;
    var persistedStartBinding = startBinding;
    var persistedEndBinding = endBinding;

    if (newSize != null) {
      final (newW, newH) = newSize;
      if (startBinding != null) {
        final scaledGap = maybeCalculateNewGapWhenScaling(
          changedElement,
          startBinding.gap,
          newW,
          newH,
          zoom: zoom,
        );
        effectiveStartBinding = PointBinding(
          elementId: startBinding.elementId,
          focus: startBinding.focus,
          gap: scaledGap,
          fixedPoint: startBinding.fixedPoint,
          unknownProperties: startBinding.unknownProperties,
        );
        if (isStartBoundToChanged) {
          persistedStartBinding = effectiveStartBinding;
        }
      }
      if (endBinding != null) {
        final scaledGap = maybeCalculateNewGapWhenScaling(
          changedElement,
          endBinding.gap,
          newW,
          newH,
          zoom: zoom,
        );
        effectiveEndBinding = PointBinding(
          elementId: endBinding.elementId,
          focus: endBinding.focus,
          gap: scaledGap,
          fixedPoint: endBinding.fixedPoint,
          unknownProperties: endBinding.unknownProperties,
        );
        if (isEndBoundToChanged) {
          persistedEndBinding = effectiveEndBinding;
        }
      }
    }

    if (arrow.elbowed ?? false) {
      final workingArrow = arrow.copyWith(
        startBinding: persistedStartBinding,
        endBinding: persistedEndBinding,
      );
      if (workingArrow.fixedSegments != null &&
          workingArrow.fixedSegments!.isNotEmpty) {
        final updatedArrow = updateElbowArrowPoints(
          workingArrow,
          byId,
          newStartBinding: persistedStartBinding,
          newEndBinding: persistedEndBinding,
          updateStartBinding: isStartBoundToChanged,
          updateEndBinding: isEndBoundToChanged,
          zoom: zoom,
        );
        if (updatedArrow != arrow) {
          updatedArrows[arrow.id] = updatedArrow;
        }
        continue;
      }
      final routed = routeElbowArrow(
        workingArrow,
        startElement: startTarget,
        endElement: endTarget,
        zoom: zoom,
      );
      if (routed.isNotEmpty) {
        final updatedArrow = normalizeElbowArrowElement(workingArrow, routed);
        if (updatedArrow != arrow) {
          updatedArrows[arrow.id] = updatedArrow;
        }
      }
      continue;
    }

    final nextPoints = List<Point2D>.of(arrow.points);
    var globalStart = Point2D(
      arrow.x + nextPoints.first.x,
      arrow.y + nextPoints.first.y,
    );
    var globalEnd = Point2D(
      arrow.x + nextPoints.last.x,
      arrow.y + nextPoints.last.y,
    );

    if (shouldUpdateStart) {
      globalStart = updateBoundPoint(
        arrow,
        true,
        effectiveStartBinding!,
        startTarget,
      );
    }
    if (shouldUpdateEnd) {
      globalEnd = updateBoundPoint(
        arrow,
        false,
        effectiveEndBinding!,
        endTarget,
      );
    }

    final nextX = globalStart.x;
    final nextY = globalStart.y;
    final originDeltaX = arrow.x - nextX;
    final originDeltaY = arrow.y - nextY;
    nextPoints[0] = const Point2D(0, 0);
    for (var i = 1; i < nextPoints.length - 1; i++) {
      nextPoints[i] = Point2D(
        nextPoints[i].x + originDeltaX,
        nextPoints[i].y + originDeltaY,
      );
    }
    nextPoints[nextPoints.length - 1] = Point2D(
      globalEnd.x - nextX,
      globalEnd.y - nextY,
    );

    final bounds = Bounds.fromPoints(nextPoints);
    final updatedArrow = arrow.copyWith(
      x: nextX,
      y: nextY,
      width: bounds.width,
      height: bounds.height,
      points: nextPoints,
      startBinding: persistedStartBinding,
      endBinding: persistedEndBinding,
    );
    if (updatedArrow != arrow) {
      updatedArrows[arrow.id] = updatedArrow;
    }
  }

  return updatedArrows;
}

/// Applies bound-arrow tracking for all changed elements in [changedIds] and
/// returns the updated scene element list along with the set of modified arrow
/// IDs.
({List<ExcalidrawElement> elements, Set<String> updatedArrowIds})
applyBoundElementsUpdates(
  List<ExcalidrawElement> elements,
  Iterable<String> changedIds, {
  Set<String>? simultaneouslyUpdated,
  Map<String, (double, double)>? previousSizes,
  double zoom = 1.0,
}) {
  final changedSet = changedIds.toSet();
  if (changedSet.isEmpty) {
    return (elements: elements, updatedArrowIds: const <String>{});
  }
  final simUpdated = simultaneouslyUpdated ?? changedSet;

  var working = elements;
  final updatedArrowIds = <String>{};

  for (final id in changedSet) {
    ExcalidrawElement? changed;
    for (final el in working) {
      if (el.id == id) {
        changed = el;
        break;
      }
    }
    if (changed == null || changed.boundElements == null) {
      continue;
    }

    final prevSize = previousSizes?[id];
    final targetForScale = prevSize == null
        ? changed
        : changed.copyWithGeometry(width: prevSize.$1, height: prevSize.$2);
    final newSize = prevSize == null ? null : (changed.width, changed.height);

    final arrowUpdates = updateBoundElements(
      targetForScale,
      working,
      simultaneouslyUpdated: simUpdated,
      newSize: newSize,
      zoom: zoom,
    );
    if (arrowUpdates.isEmpty) {
      continue;
    }
    updatedArrowIds.addAll(arrowUpdates.keys);
    working = <ExcalidrawElement>[
      for (final el in working) arrowUpdates[el.id] ?? el,
    ];
  }

  final textSync = applyBoundTextUpdates(working, <String>{
    ...changedSet,
    ...updatedArrowIds,
  });
  return (
    elements: textSync.elements,
    updatedArrowIds: <String>{...updatedArrowIds, ...textSync.updatedTextIds},
  );
}

bool _doElementsBoundsIntersect(ExcalidrawElement a, ExcalidrawElement b) {
  final boundsA = getElementBounds(a);
  final boundsB = getElementBounds(b);
  return boundsA.intersects(boundsB);
}
