import '../binding/binding_updater.dart';
import '../geometry/bounds.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import '../rough/arrowhead_geometry.dart';
import '../rough/excalidraw_rough_adapter.dart';
import '../rough/rough_types.dart';

/// Routing mode for an [ExcalidrawLinearElement].
enum LinearRoutingMode {
  /// Straight polyline segments (`roundness == null`, `elbowed != true`).
  sharp,

  /// Smooth Catmull-Rom / cubic curve (`roundness != null`, `elbowed != true`).
  round,

  /// Orthogonal elbow segments (`elbowed == true`).
  elbow,
}

/// Returns the [LinearRoutingMode] of [element].
LinearRoutingMode getLinearRoutingMode(ExcalidrawLinearElement element) {
  if (element is ExcalidrawArrowElement && (element.elbowed ?? false)) {
    return LinearRoutingMode.elbow;
  }
  return element.roundness != null
      ? LinearRoutingMode.round
      : LinearRoutingMode.sharp;
}

/// Resolves updated origin and local `points` for a `sharp` or `round` bound
/// [arrow] against the current geometry of its bound targets in
/// [elementsById].
///
/// Preserves interior multi-point vertices in scene space while normalizing the
/// arrow so `points.first == const Point2D(0, 0)`.
ExcalidrawArrowElement resolveSharpOrRoundArrowPoints(
  ExcalidrawArrowElement arrow,
  Map<String, ExcalidrawElement> elementsById,
) {
  if (arrow.points.length < 2 || (arrow.elbowed ?? false)) {
    return arrow;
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

  final startBinding = arrow.startBinding;
  if (startBinding != null) {
    final target = elementsById[startBinding.elementId];
    if (target != null && !target.isDeleted) {
      globalStart = updateBoundPoint(arrow, true, startBinding, target);
    }
  }

  final endBinding = arrow.endBinding;
  if (endBinding != null) {
    final target = elementsById[endBinding.elementId];
    if (target != null && !target.isDeleted) {
      globalEnd = updateBoundPoint(arrow, false, endBinding, target);
    }
  }

  final nextX = globalStart.x;
  final nextY = globalStart.y;
  final shiftX = arrow.x - nextX;
  final shiftY = arrow.y - nextY;
  nextPoints[0] = const Point2D(0, 0);
  for (var i = 1; i < nextPoints.length - 1; i++) {
    nextPoints[i] = Point2D(nextPoints[i].x + shiftX, nextPoints[i].y + shiftY);
  }
  nextPoints[nextPoints.length - 1] = Point2D(
    globalEnd.x - nextX,
    globalEnd.y - nextY,
  );

  final bounds = Bounds.fromPoints(nextPoints);
  return arrow.copyWith(
    x: nextX,
    y: nextY,
    width: bounds.width,
    height: bounds.height,
    points: nextPoints,
  );
}

/// Generates Rough.js drawables (body + arrowheads) for a `sharp` or `round`
/// [arrow] using Excalidraw's `linearPath` (sharp) or `curve` (round) and
/// `t = 0.3` cubic Bézier arrowhead tangents.
List<Drawable> generateSharpOrRoundArrowDrawables(
  ExcalidrawArrowElement arrow, {
  String canvasBackgroundColor = '#ffffff',
}) => generateElementDrawables(
  arrow,
  canvasBackgroundColor: canvasBackgroundColor,
);

/// Computes arrowhead coordinates for [arrow] at its start (`isStart: true`) or
/// end (`isStart: false`) endpoint from its generated body curve using
/// Excalidraw's `t = 0.3` tangent evaluation.
List<double>? computeArrowheadCoordinates(
  ExcalidrawArrowElement arrow, {
  required bool isStart,
  String canvasBackgroundColor = '#ffffff',
}) {
  final arrowhead = isStart ? arrow.startArrowhead : arrow.endArrowhead;
  if (arrowhead == null) {
    return null;
  }
  final drawables = generateSharpOrRoundArrowDrawables(
    arrow,
    canvasBackgroundColor: canvasBackgroundColor,
  );
  return getArrowheadPoints(
    arrow,
    drawables,
    isStart: isStart,
    arrowhead: arrowhead,
  );
}
