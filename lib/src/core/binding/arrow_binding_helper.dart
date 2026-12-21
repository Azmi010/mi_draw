import '../model/element_enums.dart';
import '../model/element_value_objects.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/opaque_element.dart';
import '../model/point_2d.dart';
import '../model/shape_elements.dart';
import '../model/special_elements.dart';
import 'fixed_point.dart';
import 'focus_gap.dart';
import 'target_detection.dart';

/// Result of binding an [ExcalidrawArrowElement] against scene elements.
typedef ArrowBindingCommitResult = ({
  ExcalidrawArrowElement arrow,
  Map<String, ExcalidrawElement> updatedTargets,
});

/// Returns [target] with a [BoundElement] reference for [arrowId] appended if
/// not already present.
ExcalidrawElement addBoundArrowReference(
  ExcalidrawElement target,
  String arrowId,
) {
  final existing = target.boundElements ?? const <BoundElement>[];
  if (existing.any((b) => b.id == arrowId)) {
    return target;
  }
  return copyWithBoundElements(target, <BoundElement>[
    ...existing,
    BoundElement(id: arrowId, type: BoundElementType.arrow.jsonValue),
  ]);
}

/// Detects bindable target elements at the start and end points of [arrow] and
/// returns the updated [arrow] (with `startBinding` / `endBinding`) along with
/// any modified target elements (with `boundElements` updated).
ArrowBindingCommitResult bindArrowToTargets(
  ExcalidrawArrowElement arrow,
  List<ExcalidrawElement> sceneElements, {
  double zoom = 1.0,
}) {
  if (arrow.points.length < 2) {
    return (arrow: arrow, updatedTargets: const <String, ExcalidrawElement>{});
  }

  final excludedIds = <String>{arrow.id};
  final startGlobal = Point2D(
    arrow.x + arrow.points.first.x,
    arrow.y + arrow.points.first.y,
  );
  final endGlobal = Point2D(
    arrow.x + arrow.points.last.x,
    arrow.y + arrow.points.last.y,
  );

  final startTarget = getHoveredElementForBinding(
    startGlobal,
    sceneElements,
    zoom: zoom,
    excludedIds: excludedIds,
  );

  final isElbow = arrow.elbowed ?? false;
  PointBinding? startBinding;
  var workingArrow = arrow;
  if (startTarget != null) {
    startBinding = isElbow
        ? calculateElbowFixedBinding(workingArrow, startTarget, isStart: true)
        : calculateFocusAndGap(
            workingArrow,
            startTarget,
            isStart: true,
            zoom: zoom,
          );
    workingArrow = workingArrow.copyWith(startBinding: startBinding);
  }

  final rawEndTarget = getHoveredElementForBinding(
    endGlobal,
    sceneElements,
    zoom: zoom,
    excludedIds: excludedIds,
  );
  final endTarget =
      rawEndTarget != null &&
          !isLinearElementSimpleAndAlreadyBoundOnOppositeEdge(
            workingArrow,
            rawEndTarget,
            isStart: false,
          )
      ? rawEndTarget
      : null;

  PointBinding? endBinding;
  if (endTarget != null) {
    endBinding = isElbow
        ? calculateElbowFixedBinding(workingArrow, endTarget, isStart: false)
        : calculateFocusAndGap(
            workingArrow,
            endTarget,
            isStart: false,
            zoom: zoom,
          );
    workingArrow = workingArrow.copyWith(endBinding: endBinding);
  }

  final updatedTargets = <String, ExcalidrawElement>{};
  if (startTarget != null) {
    updatedTargets[startTarget.id] = addBoundArrowReference(
      startTarget,
      workingArrow.id,
    );
  }
  if (endTarget != null) {
    final base = updatedTargets[endTarget.id] ?? endTarget;
    updatedTargets[endTarget.id] = addBoundArrowReference(
      base,
      workingArrow.id,
    );
  }

  return (arrow: workingArrow, updatedTargets: updatedTargets);
}

/// Returns a copy of [element] with its `boundElements` replaced by
/// [boundElements].
ExcalidrawElement copyWithBoundElements(
  ExcalidrawElement element,
  List<BoundElement>? boundElements,
) => switch (element) {
  ExcalidrawRectangleElement e => e.copyWith(boundElements: boundElements),
  ExcalidrawEllipseElement e => e.copyWith(boundElements: boundElements),
  ExcalidrawDiamondElement e => e.copyWith(boundElements: boundElements),
  ExcalidrawLineElement e => e.copyWith(boundElements: boundElements),
  ExcalidrawArrowElement e => e.copyWith(boundElements: boundElements),
  ExcalidrawFreedrawElement e => e.copyWith(boundElements: boundElements),
  ExcalidrawTextElement e => e.copyWith(boundElements: boundElements),
  ExcalidrawImageElement e => e.copyWith(boundElements: boundElements),
  ExcalidrawFrameElement e => e.copyWith(boundElements: boundElements),
  ExcalidrawOpaqueElement e => e.copyWith(boundElements: boundElements),
  RawExcalidrawElement e => e.copyWith(boundElements: boundElements),
  _ => element,
};
