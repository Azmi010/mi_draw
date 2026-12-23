// SnapGuide and SnapResult are immutable value objects with final fields.
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'dart:math' as math;

import '../model/excalidraw_element.dart';
import '../model/point_2d.dart';
import 'bounds.dart';
import 'element_bounds.dart';

/// Default screen-space object snapping threshold in logical pixels,
/// matching Excalidraw's `SNAP_DISTANCE`.
const double defaultSnapDistancePx = 8;

/// Tolerance for considering two snap offsets or coordinates equal.
const double _snapEpsilon = 1e-4;

/// Converts a screen-space snap threshold [distancePx] into scene units for
/// the given viewport [zoom].
double snapDistanceForZoom(
  double zoom, {
  double distancePx = defaultSnapDistancePx,
}) {
  final safeZoom = zoom > 0 && zoom.isFinite ? zoom : 1.0;
  return distancePx / safeZoom;
}

/// Rounds [value] to the nearest multiple of [gridSize].
///
/// Returns [value] unchanged when [gridSize] `<= 0` or [value] is not finite.
double snapToGridValue(double value, int gridSize) {
  if (gridSize <= 0 || !value.isFinite) {
    return value;
  }
  return (value / gridSize).round() * gridSize.toDouble();
}

/// Snaps [point] to the nearest intersection of a grid with spacing [gridSize].
///
/// Returns [point] unchanged when [gridSize] `<= 0`.
Point2D snapPointToGrid(Point2D point, int gridSize) {
  if (gridSize <= 0) {
    return point;
  }
  return Point2D(
    snapToGridValue(point.x, gridSize),
    snapToGridValue(point.y, gridSize),
  );
}

/// Computes the `(dx, dy)` translation needed to snap the top-left corner of
/// [bounds] to the nearest intersection of a grid with spacing [gridSize].
///
/// Returns `const Point2D(0, 0)` when [gridSize] `<= 0`.
Point2D getGridSnapOffset(Bounds bounds, int gridSize) {
  if (gridSize <= 0) {
    return const Point2D(0, 0);
  }
  final snappedX = snapToGridValue(bounds.minX, gridSize);
  final snappedY = snapToGridValue(bounds.minY, gridSize);
  return Point2D(snappedX - bounds.minX, snappedY - bounds.minY);
}

/// Axis orientation of a [SnapGuide].
enum SnapOrientation {
  /// Vertical guide line (constant X coordinate, aligns left/center/right).
  vertical,

  /// Horizontal guide line (constant Y coordinate, aligns top/center/bottom).
  horizontal,
}

/// Visual guide line produced by object snapping.
sealed class SnapGuide {
  /// Creates a [SnapGuide] with the given [orientation].
  const SnapGuide({required this.orientation});

  /// Orientation of this guide line.
  final SnapOrientation orientation;
}

/// Edge or center alignment guide connecting snapped anchor points.
class PointSnapGuide extends SnapGuide {
  /// Creates a [PointSnapGuide].
  PointSnapGuide({
    required super.orientation,
    required this.value,
    required this.start,
    required this.end,
    List<Point2D> points = const <Point2D>[],
  }) : points = List<Point2D>.unmodifiable(points);

  /// Aligned coordinate (X for [SnapOrientation.vertical], Y for
  /// [SnapOrientation.horizontal]).
  final double value;

  /// Minimum cross-axis extent of the guide line (Y for vertical, X for
  /// horizontal).
  final double start;

  /// Maximum cross-axis extent of the guide line (Y for vertical, X for
  /// horizontal).
  final double end;

  /// Anchor points along this guide line where small cross markers are drawn.
  final List<Point2D> points;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is! PointSnapGuide ||
        other.orientation != orientation ||
        (other.value - value).abs() > _snapEpsilon ||
        (other.start - start).abs() > _snapEpsilon ||
        (other.end - end).abs() > _snapEpsilon ||
        other.points.length != points.length) {
      return false;
    }
    for (var i = 0; i < points.length; i++) {
      if ((other.points[i].x - points[i].x).abs() > _snapEpsilon ||
          (other.points[i].y - points[i].y).abs() > _snapEpsilon) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    orientation,
    value.toStringAsFixed(3),
    start.toStringAsFixed(3),
    end.toStringAsFixed(3),
    points.length,
  );
}

/// Equal-spacing gap guide drawn between two consecutive elements.
class GapSnapGuide extends SnapGuide {
  /// Creates a [GapSnapGuide].
  const GapSnapGuide({
    required super.orientation,
    required this.crossAxis,
    required this.start,
    required this.end,
  });

  /// Position along the perpendicular axis (Y for horizontal gaps, X for
  /// vertical gaps).
  final double crossAxis;

  /// Start coordinate of the gap segment along the gap axis.
  final double start;

  /// End coordinate of the gap segment along the gap axis.
  final double end;

  /// Length of the gap in scene units.
  double get distance => (end - start).abs();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GapSnapGuide &&
          other.orientation == orientation &&
          (other.crossAxis - crossAxis).abs() <= _snapEpsilon &&
          (other.start - start).abs() <= _snapEpsilon &&
          (other.end - end).abs() <= _snapEpsilon);

  @override
  int get hashCode => Object.hash(
    orientation,
    crossAxis.toStringAsFixed(3),
    start.toStringAsFixed(3),
    end.toStringAsFixed(3),
  );
}

/// Output of [snapToObjects], containing positional adjustments and visual
/// guides to render during interactive dragging.
class SnapResult {
  /// Creates a [SnapResult].
  SnapResult({
    this.offsetX = 0,
    this.offsetY = 0,
    List<SnapGuide> guides = const <SnapGuide>[],
  }) : guides = List<SnapGuide>.unmodifiable(guides);

  /// Empty result representing no active snapping.
  static final SnapResult none = SnapResult();

  /// Horizontal adjustment in scene units to add to the unsnapped X position.
  final double offsetX;

  /// Vertical adjustment in scene units to add to the unsnapped Y position.
  final double offsetY;

  /// Visual snap guides corresponding to the active snaps.
  final List<SnapGuide> guides;

  /// Whether any horizontal or vertical snap adjustment or guide is active.
  bool get hasSnap => guides.isNotEmpty;
}

class _BestPointSnap {
  _BestPointSnap({
    required this.offset,
    required this.targetCoord,
    required this.dragBounds,
  });

  final double offset;
  final double targetCoord;
  final Bounds dragBounds;
  final List<Bounds> matchedRefBounds = <Bounds>[];
  final Set<double> matchedDragAnchors = <double>{};
}

class _BestGapSnap {
  _BestGapSnap({required this.offset, required this.guides});

  final double offset;
  final List<GapSnapGuide> guides;
}

/// Computes object edge/center and optional equal-gap snaps for moving
/// [selectionBounds] relative to [referenceElements].
///
/// The caller should exclude the elements currently being dragged (and any
/// elements coupled to them, such as bound arrows) from [referenceElements].
///
/// Returns [SnapResult.none] when [snapDistance] `<= 0` or no reference anchor
/// falls within [snapDistance].
SnapResult snapToObjects({
  required Bounds selectionBounds,
  required Iterable<ExcalidrawElement> referenceElements,
  required double snapDistance,
  bool enableGapSnapping = true,
}) {
  if (snapDistance <= 0 || !snapDistance.isFinite) {
    return SnapResult.none;
  }

  final refBounds = <Bounds>[];
  for (final element in referenceElements) {
    if (element.isDeleted) {
      continue;
    }
    final bounds = getElementBounds(element);
    if (!bounds.width.isFinite ||
        !bounds.height.isFinite ||
        (bounds.width == 0 && bounds.height == 0)) {
      continue;
    }
    refBounds.add(bounds);
  }
  if (refBounds.isEmpty) {
    return SnapResult.none;
  }

  final bestX = _findBestPointSnap(
    selectionBounds: selectionBounds,
    refBounds: refBounds,
    snapDistance: snapDistance,
    isVertical: true,
  );
  final bestY = _findBestPointSnap(
    selectionBounds: selectionBounds,
    refBounds: refBounds,
    snapDistance: snapDistance,
    isVertical: false,
  );

  var offsetX = bestX?.offset ?? 0.0;
  var offsetY = bestY?.offset ?? 0.0;
  var usePointX = bestX != null;
  var usePointY = bestY != null;

  _BestGapSnap? bestGapX;
  _BestGapSnap? bestGapY;

  if (enableGapSnapping && refBounds.length >= 2) {
    bestGapX = _findBestGapSnap(
      selectionBounds: selectionBounds,
      refBounds: refBounds,
      snapDistance: snapDistance,
      isHorizontalGap: true,
    );
    if (bestGapX != null &&
        (!usePointX || bestGapX.offset.abs() < offsetX.abs() - _snapEpsilon)) {
      offsetX = bestGapX.offset;
      usePointX = false;
    } else {
      bestGapX = null;
    }

    bestGapY = _findBestGapSnap(
      selectionBounds: selectionBounds,
      refBounds: refBounds,
      snapDistance: snapDistance,
      isHorizontalGap: false,
    );
    if (bestGapY != null &&
        (!usePointY || bestGapY.offset.abs() < offsetY.abs() - _snapEpsilon)) {
      offsetY = bestGapY.offset;
      usePointY = false;
    } else {
      bestGapY = null;
    }
  }

  if (!usePointX && !usePointY && bestGapX == null && bestGapY == null) {
    return SnapResult.none;
  }

  final snappedSelection = selectionBounds.translate(offsetX, offsetY);
  final guides = <SnapGuide>[];

  if (usePointX && bestX != null) {
    guides.add(
      _buildPointSnapGuide(
        orientation: SnapOrientation.vertical,
        value: bestX.targetCoord,
        snappedSelection: snappedSelection,
        matchedRefBounds: bestX.matchedRefBounds,
      ),
    );
  }
  if (usePointY && bestY != null) {
    guides.add(
      _buildPointSnapGuide(
        orientation: SnapOrientation.horizontal,
        value: bestY.targetCoord,
        snappedSelection: snappedSelection,
        matchedRefBounds: bestY.matchedRefBounds,
      ),
    );
  }
  if (bestGapX != null) {
    guides.addAll(bestGapX.guides);
  }
  if (bestGapY != null) {
    guides.addAll(bestGapY.guides);
  }

  return SnapResult(offsetX: offsetX, offsetY: offsetY, guides: guides);
}

_BestPointSnap? _findBestPointSnap({
  required Bounds selectionBounds,
  required List<Bounds> refBounds,
  required double snapDistance,
  required bool isVertical,
}) {
  final dragAnchors = isVertical
      ? <double>[
          selectionBounds.minX,
          selectionBounds.center.x,
          selectionBounds.maxX,
        ]
      : <double>[
          selectionBounds.minY,
          selectionBounds.center.y,
          selectionBounds.maxY,
        ];

  var minAbsOffset = snapDistance;
  _BestPointSnap? best;

  for (final ref in refBounds) {
    final refAnchors = isVertical
        ? <double>[ref.minX, ref.center.x, ref.maxX]
        : <double>[ref.minY, ref.center.y, ref.maxY];

    for (final dragValue in dragAnchors) {
      for (final refValue in refAnchors) {
        final offset = refValue - dragValue;
        final absOffset = offset.abs();
        if (absOffset > snapDistance) {
          continue;
        }
        if (best == null || absOffset < minAbsOffset - _snapEpsilon) {
          minAbsOffset = absOffset;
          best =
              _BestPointSnap(
                  offset: offset,
                  targetCoord: refValue,
                  dragBounds: selectionBounds,
                )
                ..matchedRefBounds.add(ref)
                ..matchedDragAnchors.add(dragValue);
        } else if ((absOffset - minAbsOffset).abs() <= _snapEpsilon &&
            (offset - best.offset).abs() <= _snapEpsilon) {
          best.matchedRefBounds.add(ref);
          best.matchedDragAnchors.add(dragValue);
        }
      }
    }
  }

  return best;
}

PointSnapGuide _buildPointSnapGuide({
  required SnapOrientation orientation,
  required double value,
  required Bounds snappedSelection,
  required List<Bounds> matchedRefBounds,
}) {
  final points = <Point2D>[];
  double minCross;
  double maxCross;

  if (orientation == SnapOrientation.vertical) {
    minCross = snappedSelection.minY;
    maxCross = snappedSelection.maxY;
    _addUniquePoint(points, Point2D(value, snappedSelection.minY));
    _addUniquePoint(points, Point2D(value, snappedSelection.maxY));
    for (final ref in matchedRefBounds) {
      minCross = math.min(minCross, ref.minY);
      maxCross = math.max(maxCross, ref.maxY);
      _addUniquePoint(points, Point2D(value, ref.minY));
      _addUniquePoint(points, Point2D(value, ref.maxY));
    }
  } else {
    minCross = snappedSelection.minX;
    maxCross = snappedSelection.maxX;
    _addUniquePoint(points, Point2D(snappedSelection.minX, value));
    _addUniquePoint(points, Point2D(snappedSelection.maxX, value));
    for (final ref in matchedRefBounds) {
      minCross = math.min(minCross, ref.minX);
      maxCross = math.max(maxCross, ref.maxX);
      _addUniquePoint(points, Point2D(ref.minX, value));
      _addUniquePoint(points, Point2D(ref.maxX, value));
    }
  }

  return PointSnapGuide(
    orientation: orientation,
    value: value,
    start: minCross,
    end: maxCross,
    points: points,
  );
}

void _addUniquePoint(List<Point2D> points, Point2D candidate) {
  for (final existing in points) {
    if ((existing.x - candidate.x).abs() <= _snapEpsilon &&
        (existing.y - candidate.y).abs() <= _snapEpsilon) {
      return;
    }
  }
  points.add(candidate);
}

_BestGapSnap? _findBestGapSnap({
  required Bounds selectionBounds,
  required List<Bounds> refBounds,
  required double snapDistance,
  required bool isHorizontalGap,
}) {
  // Collect reference elements that overlap on the perpendicular axis.
  final overlapping = <Bounds>[];
  for (final ref in refBounds) {
    final overlaps = isHorizontalGap
        ? ref.minY <= selectionBounds.maxY && ref.maxY >= selectionBounds.minY
        : ref.minX <= selectionBounds.maxX && ref.maxX >= selectionBounds.minX;
    if (overlaps) {
      overlapping.add(ref);
    }
  }
  if (overlapping.length < 2) {
    return null;
  }

  overlapping.sort(
    (a, b) =>
        isHorizontalGap ? a.minX.compareTo(b.minX) : a.minY.compareTo(b.minY),
  );

  var minAbsOffset = snapDistance;
  _BestGapSnap? best;

  for (var i = 0; i < overlapping.length - 1; i++) {
    final a = overlapping[i];
    final b = overlapping[i + 1];

    final aMin = isHorizontalGap ? a.minX : a.minY;
    final aMax = isHorizontalGap ? a.maxX : a.maxY;
    final bMin = isHorizontalGap ? b.minX : b.minY;
    final bMax = isHorizontalGap ? b.maxX : b.maxY;
    final gap = bMin - aMax;
    if (gap <= _snapEpsilon) {
      continue;
    }

    final dragMin = isHorizontalGap
        ? selectionBounds.minX
        : selectionBounds.minY;
    final dragMax = isHorizontalGap
        ? selectionBounds.maxX
        : selectionBounds.maxY;
    final dragSize = dragMax - dragMin;

    // 1. Place dragged element to the left/top of `a` with spacing `gap`.
    final leftTargetMax = aMin - gap;
    final leftOffset = leftTargetMax - dragMax;
    if (leftOffset.abs() <= snapDistance &&
        leftOffset.abs() < minAbsOffset - _snapEpsilon) {
      minAbsOffset = leftOffset.abs();
      final snapped = selectionBounds.translate(
        isHorizontalGap ? leftOffset : 0,
        isHorizontalGap ? 0 : leftOffset,
      );
      final crossLeft = _overlapMidpoint(snapped, a, isHorizontalGap);
      final crossAB = _overlapMidpoint(a, b, isHorizontalGap);
      best = _BestGapSnap(
        offset: leftOffset,
        guides: <GapSnapGuide>[
          GapSnapGuide(
            orientation: isHorizontalGap
                ? SnapOrientation.horizontal
                : SnapOrientation.vertical,
            crossAxis: crossLeft,
            start: leftTargetMax,
            end: aMin,
          ),
          GapSnapGuide(
            orientation: isHorizontalGap
                ? SnapOrientation.horizontal
                : SnapOrientation.vertical,
            crossAxis: crossAB,
            start: aMax,
            end: bMin,
          ),
        ],
      );
    }

    // 2. Place dragged element to the right/bottom of `b` with spacing `gap`.
    final rightTargetMin = bMax + gap;
    final rightOffset = rightTargetMin - dragMin;
    if (rightOffset.abs() <= snapDistance &&
        rightOffset.abs() < minAbsOffset - _snapEpsilon) {
      minAbsOffset = rightOffset.abs();
      final snapped = selectionBounds.translate(
        isHorizontalGap ? rightOffset : 0,
        isHorizontalGap ? 0 : rightOffset,
      );
      final crossAB = _overlapMidpoint(a, b, isHorizontalGap);
      final crossRight = _overlapMidpoint(b, snapped, isHorizontalGap);
      best = _BestGapSnap(
        offset: rightOffset,
        guides: <GapSnapGuide>[
          GapSnapGuide(
            orientation: isHorizontalGap
                ? SnapOrientation.horizontal
                : SnapOrientation.vertical,
            crossAxis: crossAB,
            start: aMax,
            end: bMin,
          ),
          GapSnapGuide(
            orientation: isHorizontalGap
                ? SnapOrientation.horizontal
                : SnapOrientation.vertical,
            crossAxis: crossRight,
            start: bMax,
            end: rightTargetMin,
          ),
        ],
      );
    }

    // 3. Center dragged element between `a` and `b` when it fits.
    if (gap > dragSize + _snapEpsilon) {
      final centerTargetMin = aMax + (gap - dragSize) / 2.0;
      final centerOffset = centerTargetMin - dragMin;
      if (centerOffset.abs() <= snapDistance &&
          centerOffset.abs() < minAbsOffset - _snapEpsilon) {
        minAbsOffset = centerOffset.abs();
        final snapped = selectionBounds.translate(
          isHorizontalGap ? centerOffset : 0,
          isHorizontalGap ? 0 : centerOffset,
        );
        final centerTargetMax = centerTargetMin + dragSize;
        final crossLeft = _overlapMidpoint(a, snapped, isHorizontalGap);
        final crossRight = _overlapMidpoint(snapped, b, isHorizontalGap);
        best = _BestGapSnap(
          offset: centerOffset,
          guides: <GapSnapGuide>[
            GapSnapGuide(
              orientation: isHorizontalGap
                  ? SnapOrientation.horizontal
                  : SnapOrientation.vertical,
              crossAxis: crossLeft,
              start: aMax,
              end: centerTargetMin,
            ),
            GapSnapGuide(
              orientation: isHorizontalGap
                  ? SnapOrientation.horizontal
                  : SnapOrientation.vertical,
              crossAxis: crossRight,
              start: centerTargetMax,
              end: bMin,
            ),
          ],
        );
      }
    }
  }

  return best;
}

double _overlapMidpoint(Bounds a, Bounds b, bool isHorizontalGap) {
  if (isHorizontalGap) {
    final lo = math.max(a.minY, b.minY);
    final hi = math.min(a.maxY, b.maxY);
    return (lo + hi) / 2.0;
  }
  final lo = math.max(a.minX, b.minX);
  final hi = math.min(a.maxX, b.maxX);
  return (lo + hi) / 2.0;
}
