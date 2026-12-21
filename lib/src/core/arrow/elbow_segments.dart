import 'dart:math' as math;

import '../binding/binding_model.dart';
import '../binding/fixed_point.dart';
import '../geometry/bindable_element_geometry.dart';
import '../math/math.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import 'elbow_router.dart';
import 'heading.dart';

/// Metadata describing an interactive midpoint handle on an orthogonal elbow
/// arrow segment.
class ElbowSegmentHandle {
  /// Creates an [ElbowSegmentHandle].
  const ElbowSegmentHandle({
    required this.segmentIndex,
    required this.start,
    required this.end,
    required this.midpoint,
    required this.isHorizontal,
    required this.isFixed,
  });

  /// 1-based segment index (`points[segmentIndex - 1] -> points[segmentIndex]`).
  final int segmentIndex;

  /// Segment start point in scene coordinates.
  final Point2D start;

  /// Segment end point in scene coordinates.
  final Point2D end;

  /// Segment midpoint in scene coordinates.
  final Point2D midpoint;

  /// Whether this segment runs horizontally.
  final bool isHorizontal;

  /// Whether this segment is currently pinned in `fixedSegments`.
  final bool isFixed;
}

/// Returns the interactive midpoint handles for every segment of an elbow
/// [arrow] in scene coordinates.
List<ElbowSegmentHandle> getElbowSegmentHandles(ExcalidrawArrowElement arrow) {
  if (!(arrow.elbowed ?? false) || arrow.points.length < 2) {
    return const <ElbowSegmentHandle>[];
  }
  final fixedIndices = <int>{
    for (final seg in arrow.fixedSegments ?? const <FixedSegment>[]) seg.index,
  };
  final handles = <ElbowSegmentHandle>[];
  for (var i = 1; i < arrow.points.length; i++) {
    final a = Point2D(
      arrow.x + arrow.points[i - 1].x,
      arrow.y + arrow.points[i - 1].y,
    );
    final b = Point2D(arrow.x + arrow.points[i].x, arrow.y + arrow.points[i].y);
    final isHorizontal = (b.y - a.y).abs() <= (b.x - a.x).abs();
    handles.add(
      ElbowSegmentHandle(
        segmentIndex: i,
        start: a,
        end: b,
        midpoint: Point2D((a.x + b.x) / 2, (a.y + b.y) / 2),
        isHorizontal: isHorizontal,
        isFixed: fixedIndices.contains(i),
      ),
    );
  }
  return handles;
}

/// Returns the [ElbowSegmentHandle] closest to [scenePoint] within
/// [hitRadiusPx] screen pixels (scaled by [zoom]), or `null` if none match.
ElbowSegmentHandle? hitTestElbowSegmentHandle(
  ExcalidrawArrowElement arrow,
  Point2D scenePoint, {
  double zoom = 1.0,
  double hitRadiusPx = 12,
}) {
  final threshold = hitRadiusPx / (zoom > 0 ? zoom : 1);
  final threshSq = threshold * threshold;
  ElbowSegmentHandle? best;
  var bestDistSq = threshSq;
  for (final handle in getElbowSegmentHandles(arrow)) {
    final dx = scenePoint.x - handle.midpoint.x;
    final dy = scenePoint.y - handle.midpoint.y;
    final distSq = dx * dx + dy * dy;
    if (distSq <= bestDistSq) {
      bestDistSq = distSq;
      best = handle;
    }
  }
  return best;
}

/// Updates an elbow [arrow]'s orthogonal polyline, `fixedSegments`,
/// `startIsSpecial`, and `endIsSpecial` flags across all 6 branches of
/// Excalidraw `v0.18.1`'s `updateElbowArrowPoints`:
///
/// 1. Renormalization (when no explicit point/segment/binding updates are given)
/// 2. Normal A* routing (when `fixedSegments` is empty)
/// 3. Segment release (`newFixedSegments.length < oldFixedSegments.length`)
/// 4. Manual segment drag (`movedSegment != null`)
/// 5. Resize pass-through (`newPoints != null && newFixedSegments != null`)
/// 6. Endpoint drag / bound target move preserving interior `fixedSegments`
ExcalidrawArrowElement updateElbowArrowPoints(
  ExcalidrawArrowElement arrow,
  Map<String, ExcalidrawElement> elementsById, {
  List<Point2D>? newPoints,
  List<FixedSegment>? newFixedSegments,
  PointBinding? newStartBinding,
  PointBinding? newEndBinding,
  bool updateStartBinding = false,
  bool updateEndBinding = false,
  FixedSegment? movedSegment,
  double zoom = 1.0,
}) {
  if (!(arrow.elbowed ?? false) || arrow.points.length < 2) {
    return arrow;
  }

  final oldFixed = arrow.fixedSegments ?? const <FixedSegment>[];
  final effectiveStartBinding = updateStartBinding
      ? newStartBinding
      : arrow.startBinding;
  final effectiveEndBinding = updateEndBinding
      ? newEndBinding
      : arrow.endBinding;
  final working = arrow.copyWith(
    startBinding: effectiveStartBinding,
    endBinding: effectiveEndBinding,
  );
  final startEl = effectiveStartBinding == null
      ? null
      : elementsById[effectiveStartBinding.elementId];
  final endEl = effectiveEndBinding == null
      ? null
      : elementsById[effectiveEndBinding.elementId];

  // Branch 5: Resize pass-through.
  if (newPoints != null && newFixedSegments != null) {
    return working.copyWith(
      points: newPoints,
      fixedSegments: newFixedSegments,
      angle: 0,
    );
  }

  // Branch 1: Renormalization.
  if (newPoints == null &&
      newFixedSegments == null &&
      !updateStartBinding &&
      !updateEndBinding &&
      movedSegment == null) {
    return _handleSegmentRenormalization(
      working,
      startElement: startEl,
      endElement: endEl,
      zoom: zoom,
    );
  }

  // Branch 3: Segment release.
  if (newFixedSegments != null && newFixedSegments.length < oldFixed.length) {
    return _handleSegmentRelease(
      working,
      oldFixed: oldFixed,
      newFixed: newFixedSegments,
      startElement: startEl,
      endElement: endEl,
      zoom: zoom,
    );
  }

  // Branch 4: Manual segment drag.
  if (movedSegment != null && newPoints == null) {
    return _handleSegmentMove(
      working,
      movedSegment: movedSegment,
      startElement: startEl,
      endElement: endEl,
    );
  }

  // Branch 2: Normal A* route when no fixed segments exist.
  final effectiveFixed = newFixedSegments ?? oldFixed;
  if (effectiveFixed.isEmpty) {
    final routed = routeElbowArrow(
      working,
      startElement: startEl,
      endElement: endEl,
      zoom: zoom,
    );
    if (routed.isEmpty) {
      return working;
    }
    return normalizeElbowArrowElement(
      working.copyWith(
        fixedSegments: null,
        startIsSpecial: false,
        endIsSpecial: false,
      ),
      routed,
    );
  }

  // Branch 6: Endpoint drag / bound target move with fixed segments.
  return _handleEndpointDrag(
    working,
    fixedSegments: effectiveFixed,
    startElement: startEl,
    endElement: endEl,
    zoom: zoom,
  );
}

/// Convenience wrapper to drag segment [segmentIndex] (1-based) of an elbow
/// [arrow] so its perpendicular axis aligns with [targetScenePoint].
ExcalidrawArrowElement moveElbowSegment(
  ExcalidrawArrowElement arrow,
  int segmentIndex,
  Point2D targetScenePoint,
  Map<String, ExcalidrawElement> elementsById,
) {
  if (!(arrow.elbowed ?? false) ||
      segmentIndex < 1 ||
      segmentIndex >= arrow.points.length) {
    return arrow;
  }
  final localA = arrow.points[segmentIndex - 1];
  final localB = arrow.points[segmentIndex];
  final isHorizontal =
      (localB.y - localA.y).abs() <= (localB.x - localA.x).abs();
  final localTarget = Point2D(
    targetScenePoint.x - arrow.x,
    targetScenePoint.y - arrow.y,
  );
  final nextA = isHorizontal
      ? Point2D(localA.x, localTarget.y)
      : Point2D(localTarget.x, localA.y);
  final nextB = isHorizontal
      ? Point2D(localB.x, localTarget.y)
      : Point2D(localTarget.x, localB.y);

  return updateElbowArrowPoints(
    arrow,
    elementsById,
    movedSegment: FixedSegment(index: segmentIndex, start: nextA, end: nextB),
  );
}

/// Convenience wrapper to release a previously pinned segment at
/// [segmentIndex] (1-based), matching Excalidraw's double-click release.
ExcalidrawArrowElement releaseElbowFixedSegment(
  ExcalidrawArrowElement arrow,
  int segmentIndex,
  Map<String, ExcalidrawElement> elementsById, {
  double zoom = 1.0,
}) {
  final oldFixed = arrow.fixedSegments;
  if (oldFixed == null || oldFixed.isEmpty) {
    return arrow;
  }
  final remaining = <FixedSegment>[
    for (final seg in oldFixed)
      if (seg.index != segmentIndex) seg,
  ];
  if (remaining.length == oldFixed.length) {
    return arrow;
  }
  final released = updateElbowArrowPoints(
    arrow,
    elementsById,
    newFixedSegments: remaining,
    zoom: zoom,
  );
  if (remaining.isEmpty) {
    // Matches Excalidraw's double-mutation cleanup when last fixed segment is
    // released.
    return updateElbowArrowPoints(released, elementsById, zoom: zoom);
  }
  return released;
}

ExcalidrawArrowElement _handleSegmentRenormalization(
  ExcalidrawArrowElement arrow, {
  ExcalidrawElement? startElement,
  ExcalidrawElement? endElement,
  double zoom = 1.0,
}) {
  final globalPoints = _toGlobalPoints(arrow);
  final oldFixed = arrow.fixedSegments ?? const <FixedSegment>[];
  if (oldFixed.isEmpty) {
    final routed = routeElbowArrow(
      arrow,
      startElement: startElement,
      endElement: endElement,
      zoom: zoom,
    );
    if (routed.isEmpty) {
      return arrow;
    }
    return normalizeElbowArrowElement(
      arrow.copyWith(
        fixedSegments: null,
        startIsSpecial: false,
        endIsSpecial: false,
      ),
      routed,
    );
  }

  final keptFixed = <FixedSegment>[];
  final nextGlobal = List<Point2D>.of(globalPoints);
  final fixedByIndex = <int, FixedSegment>{
    for (final seg in oldFixed) seg.index: seg,
  };

  // Collapse collinear interior points and short segments.
  final mappedIndices = <int, int>{};
  final collapsed = <Point2D>[nextGlobal.first];
  mappedIndices[0] = 0;

  for (var i = 1; i < nextGlobal.length - 1; i++) {
    final prev = collapsed.last;
    final curr = nextGlobal[i];
    final next = nextGlobal[i + 1];
    final segLen = pointDistance(prev, curr);
    final prevH = (curr.y - prev.y).abs() <= (curr.x - prev.x).abs();
    final nextH = (next.y - curr.y).abs() <= (next.x - curr.x).abs();
    if (segLen < elbowDedupThreshold || prevH == nextH) {
      mappedIndices[i] = collapsed.length - 1;
      continue;
    }
    collapsed.add(curr);
    mappedIndices[i] = collapsed.length - 1;
  }
  collapsed.add(nextGlobal.last);
  mappedIndices[nextGlobal.length - 1] = collapsed.length - 1;

  final origin = collapsed.first;
  for (final entry in fixedByIndex.entries) {
    final oldIdx = entry.key;
    final newStartIdx = mappedIndices[oldIdx - 1];
    final newEndIdx = mappedIndices[oldIdx];
    if (newStartIdx == null || newEndIdx == null || newStartIdx == newEndIdx) {
      continue;
    }
    final newIndex = newEndIdx;
    if (newIndex <= 1 || newIndex >= collapsed.length - 1) {
      continue;
    }
    final s = collapsed[newIndex - 1];
    final e = collapsed[newIndex];
    keptFixed.add(
      FixedSegment(
        index: newIndex,
        start: Point2D(s.x - origin.x, s.y - origin.y),
        end: Point2D(e.x - origin.x, e.y - origin.y),
      ),
    );
  }

  if (keptFixed.isEmpty) {
    final routed = routeElbowArrow(
      arrow,
      startElement: startElement,
      endElement: endElement,
      zoom: zoom,
    );
    if (routed.isNotEmpty) {
      return normalizeElbowArrowElement(
        arrow.copyWith(
          fixedSegments: null,
          startIsSpecial: false,
          endIsSpecial: false,
        ),
        routed,
      );
    }
  }

  keptFixed.sort((a, b) => a.index.compareTo(b.index));
  return normalizeElbowArrowElement(
    arrow.copyWith(fixedSegments: keptFixed.isEmpty ? null : keptFixed),
    collapsed,
  );
}

ExcalidrawArrowElement _handleSegmentRelease(
  ExcalidrawArrowElement arrow, {
  required List<FixedSegment> oldFixed,
  required List<FixedSegment> newFixed,
  ExcalidrawElement? startElement,
  ExcalidrawElement? endElement,
  double zoom = 1.0,
}) {
  if (newFixed.isEmpty) {
    final routed = routeElbowArrow(
      arrow,
      startElement: startElement,
      endElement: endElement,
      zoom: zoom,
    );
    if (routed.isEmpty) {
      return arrow.copyWith(fixedSegments: null);
    }
    return normalizeElbowArrowElement(
      arrow.copyWith(
        fixedSegments: null,
        startIsSpecial: false,
        endIsSpecial: false,
      ),
      routed,
    );
  }

  final newIndices = <int>{for (final s in newFixed) s.index};
  final released = oldFixed.firstWhere(
    (s) => !newIndices.contains(s.index),
    orElse: () => oldFixed.first,
  );

  final sortedNew = List<FixedSegment>.of(newFixed)
    ..sort((a, b) => a.index.compareTo(b.index));

  FixedSegment? prevFixed;
  FixedSegment? nextFixed;
  for (final seg in sortedNew) {
    if (seg.index < released.index) {
      prevFixed = seg;
    } else if (seg.index > released.index && nextFixed == null) {
      nextFixed = seg;
    }
  }

  final globalPoints = _toGlobalPoints(arrow);
  final spliceStartIdx = prevFixed != null ? prevFixed.index : 0;
  final spliceEndIdx = nextFixed != null
      ? nextFixed.index - 1
      : globalPoints.length - 1;
  final subStart = globalPoints[spliceStartIdx];
  final subEnd = globalPoints[spliceEndIdx];

  final subArrow = arrow.copyWith(
    x: subStart.x,
    y: subStart.y,
    points: <Point2D>[
      const Point2D(0, 0),
      Point2D(subEnd.x - subStart.x, subEnd.y - subStart.y),
    ],
    startBinding: prevFixed == null ? arrow.startBinding : null,
    endBinding: nextFixed == null ? arrow.endBinding : null,
    fixedSegments: null,
  );

  final subRouted = routeElbowArrow(
    subArrow,
    startElement: prevFixed == null ? startElement : null,
    endElement: nextFixed == null ? endElement : null,
    zoom: zoom,
  );

  if (subRouted.isEmpty) {
    return arrow.copyWith(fixedSegments: sortedNew);
  }

  final merged = <Point2D>[
    ...globalPoints.sublist(0, spliceStartIdx),
    ...subRouted,
    ...globalPoints.sublist(spliceEndIdx + 1),
  ];

  final indexDelta = subRouted.length - (spliceEndIdx - spliceStartIdx + 1);
  final origin = merged.first;
  final updatedFixed = <FixedSegment>[
    for (final seg in sortedNew)
      () {
        final nextIdx = seg.index > released.index
            ? seg.index + indexDelta
            : seg.index;
        final clamped = nextIdx.clamp(1, merged.length - 1);
        final s = merged[clamped - 1];
        final e = merged[clamped];
        return FixedSegment(
          index: clamped,
          start: Point2D(s.x - origin.x, s.y - origin.y),
          end: Point2D(e.x - origin.x, e.y - origin.y),
        );
      }(),
  ];

  return normalizeElbowArrowElement(
    arrow.copyWith(fixedSegments: updatedFixed),
    merged,
  );
}

ExcalidrawArrowElement _handleSegmentMove(
  ExcalidrawArrowElement arrow, {
  required FixedSegment movedSegment,
  ExcalidrawElement? startElement,
  ExcalidrawElement? endElement,
}) {
  final globalPoints = _toGlobalPoints(arrow);
  var segIdx = movedSegment.index;
  if (segIdx < 1 || segIdx >= globalPoints.length) {
    return arrow;
  }

  final fixedMap = <int, FixedSegment>{
    for (final seg in arrow.fixedSegments ?? const <FixedSegment>[])
      seg.index: seg,
  };

  final segStartGlobal = Point2D(
    arrow.x + movedSegment.start.x,
    arrow.y + movedSegment.start.y,
  );
  final segEndGlobal = Point2D(
    arrow.x + movedSegment.end.x,
    arrow.y + movedSegment.end.y,
  );
  final isHorizontal =
      (segEndGlobal.y - segStartGlobal.y).abs() <=
      (segEndGlobal.x - segStartGlobal.x).abs();

  var startIsSpecial = arrow.startIsSpecial;
  var endIsSpecial = arrow.endIsSpecial;

  // Moving the very first segment of a bound arrow inserts an orthogonal dogleg
  // so the bound endpoint stays attached to its target.
  if (segIdx == 1 && startElement != null) {
    final anchor = globalPoints.first;
    final inserted = isHorizontal
        ? Point2D(anchor.x, segStartGlobal.y)
        : Point2D(segStartGlobal.x, anchor.y);
    final padPoint = _ensureMinDogleg(anchor, inserted, isHorizontal);
    globalPoints.insert(1, padPoint);
    segIdx = 2;
    final shifted = <int, FixedSegment>{};
    for (final entry in fixedMap.entries) {
      shifted[entry.key + 1] = FixedSegment(
        index: entry.key + 1,
        start: entry.value.start,
        end: entry.value.end,
      );
    }
    fixedMap
      ..clear()
      ..addAll(shifted);
    startIsSpecial = false;
  }

  // Moving the very last segment of a bound arrow inserts an orthogonal dogleg
  // before the bound end endpoint.
  if (segIdx == globalPoints.length - 1 && endElement != null) {
    final anchor = globalPoints.last;
    final inserted = isHorizontal
        ? Point2D(anchor.x, segEndGlobal.y)
        : Point2D(segEndGlobal.x, anchor.y);
    final padPoint = _ensureMinDogleg(anchor, inserted, isHorizontal);
    globalPoints.insert(globalPoints.length - 1, padPoint);
    endIsSpecial = false;
  }

  // Shift the moved segment along its perpendicular axis so neighbors stay
  // orthogonal.
  if (isHorizontal) {
    globalPoints[segIdx - 1] = Point2D(
      globalPoints[segIdx - 1].x,
      segStartGlobal.y,
    );
    globalPoints[segIdx] = Point2D(globalPoints[segIdx].x, segEndGlobal.y);
  } else {
    globalPoints[segIdx - 1] = Point2D(
      segStartGlobal.x,
      globalPoints[segIdx - 1].y,
    );
    globalPoints[segIdx] = Point2D(segEndGlobal.x, globalPoints[segIdx].y);
  }

  fixedMap[segIdx] = FixedSegment(
    index: segIdx,
    start: globalPoints[segIdx - 1],
    end: globalPoints[segIdx],
  );

  // Normalize all fixed segment coordinates to arrow-local origin.
  final origin = globalPoints.first;
  final nextFixed = <FixedSegment>[];
  final sortedKeys = fixedMap.keys.toList()..sort();
  for (final key in sortedKeys) {
    if (key < 1 || key >= globalPoints.length) {
      continue;
    }
    final s = globalPoints[key - 1];
    final e = globalPoints[key];
    nextFixed.add(
      FixedSegment(
        index: key,
        start: Point2D(s.x - origin.x, s.y - origin.y),
        end: Point2D(e.x - origin.x, e.y - origin.y),
      ),
    );
  }

  return normalizeElbowArrowElement(
    arrow.copyWith(
      fixedSegments: nextFixed,
      startIsSpecial: startIsSpecial,
      endIsSpecial: endIsSpecial,
    ),
    globalPoints,
  );
}

ExcalidrawArrowElement _handleEndpointDrag(
  ExcalidrawArrowElement arrow, {
  required List<FixedSegment> fixedSegments,
  ExcalidrawElement? startElement,
  ExcalidrawElement? endElement,
  double zoom = 1.0,
}) {
  final globalPoints = _toGlobalPoints(arrow);
  var startIsSpecial = arrow.startIsSpecial ?? false;
  var endIsSpecial = arrow.endIsSpecial ?? false;

  final updatedFixed = List<FixedSegment>.of(fixedSegments)
    ..sort((a, b) => a.index.compareTo(b.index));

  Point2D resolveBoundEnd(
    ExcalidrawElement? el,
    PointBinding? binding,
    Point2D fallback,
    bool isStart,
  ) {
    if (el == null) {
      return fallback;
    }
    final fixedGlobal = getGlobalFixedPointForBindableElement(
      binding?.fixedPoint ?? const Point2D(0, 0),
      el,
    );
    if ((distanceToBindableElement(el, fixedGlobal) - fixedBindingDistance)
            .abs() >
        0.01) {
      return snapPointToElementOutline(fixedGlobal, el);
    }
    return fixedGlobal;
  }

  final newStart = resolveBoundEnd(
    startElement,
    arrow.startBinding,
    globalPoints.first,
    true,
  );
  final newEnd = resolveBoundEnd(
    endElement,
    arrow.endBinding,
    globalPoints.last,
    false,
  );

  globalPoints[0] = newStart;
  globalPoints[globalPoints.length - 1] = newEnd;

  // Toggle startIsSpecial when the start heading becomes parallel to the 2nd
  // segment while preserving interior fixed segments.
  if (startElement != null && globalPoints.length >= 3) {
    final pad = distanceToBindableElement(startElement, newStart);
    final startH = headingForPointFromElement(
      startElement,
      elementAabbForElbow(startElement, <double>[pad, pad, pad, pad]),
      newStart,
    );
    final p1 = globalPoints[1];
    final p2 = globalPoints[2];
    final secondIsH = (p2.y - p1.y).abs() <= (p2.x - p1.x).abs();

    if (startH.isHorizontal == secondIsH) {
      if (!startIsSpecial) {
        final dogleg = startH.isHorizontal
            ? Point2D(newStart.x + startH.dx * elbowBasePadding, newStart.y)
            : Point2D(newStart.x, newStart.y + startH.dy * elbowBasePadding);
        globalPoints.insert(1, dogleg);
        for (var i = 0; i < updatedFixed.length; i++) {
          final seg = updatedFixed[i];
          updatedFixed[i] = FixedSegment(
            index: seg.index + 1,
            start: seg.start,
            end: seg.end,
          );
        }
        startIsSpecial = true;
      } else {
        globalPoints[1] = startH.isHorizontal
            ? Point2D(newStart.x + startH.dx * elbowBasePadding, newStart.y)
            : Point2D(newStart.x, newStart.y + startH.dy * elbowBasePadding);
      }
      if (globalPoints.length > 2) {
        final next = globalPoints[2];
        globalPoints[2] = secondIsH
            ? Point2D(next.x, globalPoints[1].y)
            : Point2D(globalPoints[1].x, next.y);
      }
    } else {
      if (startIsSpecial && globalPoints.length >= 4) {
        globalPoints.removeAt(1);
        for (var i = 0; i < updatedFixed.length; i++) {
          final seg = updatedFixed[i];
          updatedFixed[i] = FixedSegment(
            index: math.max(1, seg.index - 1),
            start: seg.start,
            end: seg.end,
          );
        }
        startIsSpecial = false;
      }
      globalPoints[1] = startH.isHorizontal
          ? Point2D(globalPoints[1].x, newStart.y)
          : Point2D(newStart.x, globalPoints[1].y);
    }
  }

  // Toggle endIsSpecial when the end heading becomes parallel to the
  // second-to-last segment.
  if (endElement != null && globalPoints.length >= 3) {
    final lastIdx = globalPoints.length - 1;
    final pad = distanceToBindableElement(endElement, newEnd);
    final endH = headingForPointFromElement(
      endElement,
      elementAabbForElbow(endElement, <double>[pad, pad, pad, pad]),
      newEnd,
    );
    final prev1 = globalPoints[lastIdx - 1];
    final prev2 = globalPoints[lastIdx - 2];
    final secondLastIsH =
        (prev1.y - prev2.y).abs() <= (prev1.x - prev2.x).abs();

    if (endH.isHorizontal == secondLastIsH) {
      if (!endIsSpecial) {
        final dogleg = endH.isHorizontal
            ? Point2D(newEnd.x + endH.dx * elbowBasePadding, newEnd.y)
            : Point2D(newEnd.x, newEnd.y + endH.dy * elbowBasePadding);
        globalPoints.insert(lastIdx, dogleg);
        endIsSpecial = true;
      } else {
        globalPoints[lastIdx - 1] = endH.isHorizontal
            ? Point2D(newEnd.x + endH.dx * elbowBasePadding, newEnd.y)
            : Point2D(newEnd.x, newEnd.y + endH.dy * elbowBasePadding);
      }
      if (globalPoints.length >= 4) {
        final dIdx = globalPoints.length - 2;
        final pPrev = globalPoints[dIdx - 1];
        globalPoints[dIdx - 1] = secondLastIsH
            ? Point2D(pPrev.x, globalPoints[dIdx].y)
            : Point2D(globalPoints[dIdx].x, pPrev.y);
      }
    } else {
      if (endIsSpecial && globalPoints.length >= 4) {
        globalPoints.removeAt(lastIdx - 1);
        endIsSpecial = false;
      }
      final newPrevIdx = globalPoints.length - 2;
      globalPoints[newPrevIdx] = endH.isHorizontal
          ? Point2D(globalPoints[newPrevIdx].x, newEnd.y)
          : Point2D(newEnd.x, globalPoints[newPrevIdx].y);
    }
  }

  final origin = globalPoints.first;
  final normalizedFixed = <FixedSegment>[
    for (final seg in updatedFixed)
      if (seg.index >= 1 && seg.index < globalPoints.length)
        FixedSegment(
          index: seg.index,
          start: Point2D(
            globalPoints[seg.index - 1].x - origin.x,
            globalPoints[seg.index - 1].y - origin.y,
          ),
          end: Point2D(
            globalPoints[seg.index].x - origin.x,
            globalPoints[seg.index].y - origin.y,
          ),
        ),
  ];

  return normalizeElbowArrowElement(
    arrow.copyWith(
      fixedSegments: normalizedFixed.isEmpty ? null : normalizedFixed,
      startIsSpecial: startIsSpecial,
      endIsSpecial: endIsSpecial,
    ),
    globalPoints,
  );
}

List<Point2D> _toGlobalPoints(ExcalidrawArrowElement arrow) => <Point2D>[
  for (final p in arrow.points) Point2D(arrow.x + p.x, arrow.y + p.y),
];

Point2D _ensureMinDogleg(
  Point2D anchor,
  Point2D inserted,
  bool movedIsHorizontal,
) {
  final dist = movedIsHorizontal
      ? (inserted.y - anchor.y).abs()
      : (inserted.x - anchor.x).abs();
  if (dist >= elbowDedupThreshold) {
    return inserted;
  }
  return movedIsHorizontal
      ? Point2D(inserted.x, anchor.y + elbowBasePadding)
      : Point2D(anchor.x + elbowBasePadding, inserted.y);
}
