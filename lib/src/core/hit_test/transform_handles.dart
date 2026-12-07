import 'dart:math' as math;

import '../geometry/bounds.dart';
import '../geometry/element_bounds.dart';
import '../math/math.dart';
import '../model/excalidraw_element.dart';
import '../model/point_2d.dart';

/// Default visual size of square corner/edge handles in screen pixels.
const double defaultHandleSize = 8;

/// Default gap between the top-center edge and the rotation handle in screen
/// pixels.
const double defaultRotationHandleGap = 22;

/// Default touch hit-test radius around a transform handle in screen pixels
/// (`22 px` radius = `44 dp` touch target diameter per NFR-05).
const double defaultTouchHandleHitRadius = 22;

/// Default pointer (mouse) hit-test radius around a transform handle in screen
/// pixels.
const double defaultMouseHandleHitRadius = 12;

/// Minimum screen-pixel span required before showing midpoint edge handles
/// (`n`, `s`, `e`, `w`) so they do not crowd corner handles on tiny shapes.
const double minEdgeHandleSpanPx = 28;

/// Handle types on a selection bounding box.
enum TransformHandleType {
  /// Top-left corner resize handle.
  nw,

  /// Top-center edge resize handle.
  n,

  /// Top-right corner resize handle.
  ne,

  /// Middle-right edge resize handle.
  e,

  /// Bottom-right corner resize handle.
  se,

  /// Bottom-center edge resize handle.
  s,

  /// Bottom-left corner resize handle.
  sw,

  /// Middle-left edge resize handle.
  w,

  /// Rotation handle above the top-center edge.
  rotation,
}

/// Computed scene-space geometry of the selection box and its transform handles.
class TransformHandlesLayout {
  /// Creates a [TransformHandlesLayout].
  const TransformHandlesLayout({
    required this.box,
    required this.center,
    required this.angle,
    required this.handles,
    required this.topCenter,
  });

  /// Unrotated selection bounding box in scene coordinates (including padding).
  final Bounds box;

  /// Rotation center in scene coordinates.
  final Point2D center;

  /// Rotation angle in radians (`0` for multi-selection).
  final double angle;

  /// Scene-space center of each visible handle.
  final Map<TransformHandleType, Point2D> handles;

  /// Scene-space position of the top-center edge (used to draw the rotation
  /// handle stem).
  final Point2D topCenter;
}

/// Computes the selection box and transform handle positions in scene
/// coordinates for [selectedElements] at [zoom].
///
/// Returns `null` if [selectedElements] is empty.
TransformHandlesLayout? computeTransformHandles(
  List<ExcalidrawElement> selectedElements, {
  required double zoom,
  double rotationHandleGap = defaultRotationHandleGap,
}) {
  if (selectedElements.isEmpty) {
    return null;
  }
  final safeZoom = zoom > 0 ? zoom : 1.0;
  final pad = (selectedElements.length > 1 ? 6.0 : 4.0) / safeZoom;

  late final Bounds box;
  late final Point2D center;
  late final double angle;

  if (selectedElements.length == 1) {
    final element = selectedElements.first;
    final coords = getElementAbsoluteCoords(element);
    final minX = math.min(coords.x1, coords.x2) - pad;
    final maxX = math.max(coords.x1, coords.x2) + pad;
    final minY = math.min(coords.y1, coords.y2) - pad;
    final maxY = math.max(coords.y1, coords.y2) + pad;
    box = Bounds(minX, minY, maxX, maxY);
    center = coords.center;
    angle = element.angle;
  } else {
    final common = getCommonBounds(selectedElements);
    box = common.expand(pad);
    center = box.center;
    angle = 0;
  }

  Point2D toScene(double x, double y) {
    final p = Point2D(x, y);
    return angle == 0 ? p : pointRotateRadians(p, center, angle);
  }

  final cx = (box.minX + box.maxX) / 2.0;
  final cy = (box.minY + box.maxY) / 2.0;
  final screenW = box.width * safeZoom;
  final screenH = box.height * safeZoom;
  final gapScene = rotationHandleGap / safeZoom;

  final handles = <TransformHandleType, Point2D>{
    TransformHandleType.nw: toScene(box.minX, box.minY),
    TransformHandleType.ne: toScene(box.maxX, box.minY),
    TransformHandleType.se: toScene(box.maxX, box.maxY),
    TransformHandleType.sw: toScene(box.minX, box.maxY),
    if (screenW >= minEdgeHandleSpanPx) ...<TransformHandleType, Point2D>{
      TransformHandleType.n: toScene(cx, box.minY),
      TransformHandleType.s: toScene(cx, box.maxY),
    },
    if (screenH >= minEdgeHandleSpanPx) ...<TransformHandleType, Point2D>{
      TransformHandleType.e: toScene(box.maxX, cy),
      TransformHandleType.w: toScene(box.minX, cy),
    },
    TransformHandleType.rotation: toScene(cx, box.minY - gapScene),
  };

  return TransformHandlesLayout(
    box: box,
    center: center,
    angle: angle,
    handles: handles,
    topCenter: toScene(cx, box.minY),
  );
}

/// Hit-tests [scenePoint] against the transform handles in [layout], returning
/// the closest [TransformHandleType] within [hitRadiusPx] (in screen pixels),
/// or `null` if none are hit.
TransformHandleType? hitTestTransformHandles(
  TransformHandlesLayout layout,
  Point2D scenePoint, {
  required double zoom,
  double hitRadiusPx = defaultTouchHandleHitRadius,
}) {
  final safeZoom = zoom > 0 ? zoom : 1.0;
  final maxDistSq = math.pow(
    (hitRadiusPx < 0 ? 0.0 : hitRadiusPx) / safeZoom,
    2,
  );

  TransformHandleType? closestHandle;
  var closestDistSq = double.infinity;

  for (final entry in layout.handles.entries) {
    final distSq = pointDistanceSquared(scenePoint, entry.value);
    if (distSq <= maxDistSq && distSq < closestDistSq) {
      closestDistSq = distSq;
      closestHandle = entry.key;
    }
  }
  return closestHandle;
}
