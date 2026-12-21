import '../model/element_enums.dart';
import '../model/element_value_objects.dart';
import '../model/excalidraw_element.dart';
import '../model/linear_elements.dart';
import '../model/point_2d.dart';
import '../model/special_elements.dart';
import 'arrow_binding_helper.dart';
import 'fixed_point.dart';
import 'focus_gap.dart';
import 'target_detection.dart';

/// Fixes `startBinding`, `endBinding`, and `boundElements` on duplicated
/// elements so copies only reference other copies inside [origToNewId].
///
/// [originals] and [copies] must have the same length and corresponding order.
/// Dangling references to elements that were not duplicated are cleared.
List<ExcalidrawElement> fixBindingsAfterDuplication(
  List<ExcalidrawElement> originals,
  List<ExcalidrawElement> copies,
  Map<String, String> origToNewId,
) {
  final result = <ExcalidrawElement>[];
  for (var i = 0; i < copies.length; i++) {
    final original = originals[i];
    var copy = copies[i];

    // Rewrite boundElements references on shapes/containers.
    final origBound = original.boundElements;
    if (origBound != null && origBound.isNotEmpty) {
      final remapped = <BoundElement>[
        for (final entry in origBound)
          if (origToNewId[entry.id] case final newId?)
            BoundElement(
              id: newId,
              type: entry.type,
              unknownProperties: entry.unknownProperties,
            ),
      ];
      copy = copyWithBoundElements(copy, remapped.isEmpty ? null : remapped);
    }

    // Rewrite arrow startBinding / endBinding references.
    if (original is ExcalidrawArrowElement && copy is ExcalidrawArrowElement) {
      final nextStart = _remapPointBinding(original.startBinding, origToNewId);
      final nextEnd = _remapPointBinding(original.endBinding, origToNewId);
      copy = copy.copyWith(startBinding: nextStart, endBinding: nextEnd);
    }

    result.add(copy);
  }
  return result;
}

/// Removes dangling binding references across [elements] after deleting
/// [deletedIds].
///
/// Returns the updated element list and the IDs of all non-deleted elements
/// whose bindings or `boundElements` were modified.
({List<ExcalidrawElement> elements, Set<String> affectedIds})
fixBindingsAfterDeletion(
  List<ExcalidrawElement> elements,
  Set<String> deletedIds,
) {
  if (deletedIds.isEmpty) {
    return (elements: elements, affectedIds: const <String>{});
  }

  final affectedIds = <String>{};
  final nextElements = <ExcalidrawElement>[];

  for (final element in elements) {
    if (element.isDeleted || deletedIds.contains(element.id)) {
      nextElements.add(element);
      continue;
    }

    var updated = element;

    if (updated is ExcalidrawArrowElement) {
      final clearStart =
          updated.startBinding != null &&
          deletedIds.contains(updated.startBinding!.elementId);
      final clearEnd =
          updated.endBinding != null &&
          deletedIds.contains(updated.endBinding!.elementId);
      if (clearStart || clearEnd) {
        updated = updated.copyWith(
          startBinding: clearStart ? null : updated.startBinding,
          endBinding: clearEnd ? null : updated.endBinding,
        );
      }
    }

    if (updated is ExcalidrawTextElement &&
        updated.containerId != null &&
        deletedIds.contains(updated.containerId)) {
      updated = updated.copyWith(containerId: null);
    }

    final bound = updated.boundElements;
    if (bound != null && bound.any((b) => deletedIds.contains(b.id))) {
      final filtered = <BoundElement>[
        for (final entry in bound)
          if (!deletedIds.contains(entry.id)) entry,
      ];
      updated = copyWithBoundElements(
        updated,
        filtered.isEmpty ? null : filtered,
      );
    }

    if (updated != element) {
      affectedIds.add(updated.id);
    }
    nextElements.add(updated);
  }

  return (elements: nextElements, affectedIds: affectedIds);
}

/// Updates bindings for an arrow after an endpoint drag or shaft drag.
///
/// - For endpoint drags ([isEndpointDrag] is `true`), recomputes the binding
///   for the dragged endpoint (`isStart`), enforces the 2-point same-target
///   guard, and refreshes the opposite bound endpoint for simple arrows.
/// - For shaft/joint drags ([isEndpointDrag] is `false`), elbow arrows keep
///   their existing bindings intact while simple arrows unbind any endpoint
///   that moved outside [bindingBorderTest].
ArrowBindingCommitResult bindOrUnbindLinearElement(
  ExcalidrawArrowElement arrow,
  List<ExcalidrawElement> sceneElements, {
  bool isEndpointDrag = false,
  bool isStart = true,
  double zoom = 1.0,
}) {
  if (arrow.points.length < 2) {
    return (arrow: arrow, updatedTargets: const <String, ExcalidrawElement>{});
  }

  final byId = <String, ExcalidrawElement>{
    for (final element in sceneElements) element.id: element,
  };
  final isElbow = arrow.elbowed ?? false;
  final startGlobal = Point2D(
    arrow.x + arrow.points.first.x,
    arrow.y + arrow.points.first.y,
  );
  final endGlobal = Point2D(
    arrow.x + arrow.points.last.x,
    arrow.y + arrow.points.last.y,
  );

  final oldStartId = arrow.startBinding?.elementId;
  final oldEndId = arrow.endBinding?.elementId;

  var nextStart = arrow.startBinding;
  var nextEnd = arrow.endBinding;

  if (isEndpointDrag) {
    final excluded = <String>{arrow.id};
    final draggedPt = isStart ? startGlobal : endGlobal;
    final hovered = getHoveredElementForBinding(
      draggedPt,
      sceneElements,
      zoom: zoom,
      excludedIds: excluded,
    );
    final allowed =
        hovered != null &&
            !isLinearElementSimpleAndAlreadyBoundOnOppositeEdge(
              arrow,
              hovered,
              isStart: isStart,
            )
        ? hovered
        : null;

    final newBinding = allowed == null
        ? null
        : (isElbow
              ? calculateElbowFixedBinding(arrow, allowed, isStart: isStart)
              : calculateFocusAndGap(
                  arrow,
                  allowed,
                  isStart: isStart,
                  zoom: zoom,
                ));

    if (isStart) {
      nextStart = newBinding;
      // For simple arrows, refresh opposite bound end's focus/gap too.
      if (!isElbow && nextEnd != null) {
        final otherTarget = byId[nextEnd.elementId];
        if (otherTarget != null && !otherTarget.isDeleted) {
          nextEnd = calculateFocusAndGap(
            arrow,
            otherTarget,
            isStart: false,
            zoom: zoom,
          );
        }
      }
    } else {
      nextEnd = newBinding;
      if (!isElbow && nextStart != null) {
        final otherTarget = byId[nextStart.elementId];
        if (otherTarget != null && !otherTarget.isDeleted) {
          nextStart = calculateFocusAndGap(
            arrow,
            otherTarget,
            isStart: true,
            zoom: zoom,
          );
        }
      }
    }
  } else if (!isElbow) {
    // Simple arrow shaft drag: preserve bindings only if still close to target.
    if (nextStart != null) {
      final target = byId[nextStart.elementId];
      if (target == null ||
          target.isDeleted ||
          !bindingBorderTest(target, startGlobal, zoom: zoom)) {
        nextStart = null;
      } else {
        nextStart = calculateFocusAndGap(
          arrow,
          target,
          isStart: true,
          zoom: zoom,
        );
      }
    }
    if (nextEnd != null) {
      final target = byId[nextEnd.elementId];
      if (target == null ||
          target.isDeleted ||
          !bindingBorderTest(target, endGlobal, zoom: zoom)) {
        nextEnd = null;
      } else {
        nextEnd = calculateFocusAndGap(
          arrow,
          target,
          isStart: false,
          zoom: zoom,
        );
      }
    }
  }

  final updatedArrow = arrow.copyWith(
    startBinding: nextStart,
    endBinding: nextEnd,
  );
  final updatedTargets = <String, ExcalidrawElement>{};

  void syncTarget(String? id, bool shouldBeBound) {
    if (id == null) {
      return;
    }
    final target = updatedTargets[id] ?? byId[id];
    if (target == null) {
      return;
    }
    final existing = target.boundElements ?? const <BoundElement>[];
    final hasRef = existing.any((b) => b.id == arrow.id);
    if (shouldBeBound && !hasRef) {
      updatedTargets[id] = copyWithBoundElements(target, <BoundElement>[
        ...existing,
        BoundElement(id: arrow.id, type: BoundElementType.arrow.jsonValue),
      ]);
    } else if (!shouldBeBound && hasRef) {
      final filtered = <BoundElement>[
        for (final entry in existing)
          if (entry.id != arrow.id) entry,
      ];
      updatedTargets[id] = copyWithBoundElements(
        target,
        filtered.isEmpty ? null : filtered,
      );
    }
  }

  final newStartId = nextStart?.elementId;
  final newEndId = nextEnd?.elementId;
  final allIds = <String>{?oldStartId, ?oldEndId, ?newStartId, ?newEndId};
  for (final id in allIds) {
    syncTarget(id, id == newStartId || id == newEndId);
  }

  return (arrow: updatedArrow, updatedTargets: updatedTargets);
}

PointBinding? _remapPointBinding(
  PointBinding? binding,
  Map<String, String> origToNewId,
) {
  if (binding == null) {
    return null;
  }
  final newTargetId = origToNewId[binding.elementId];
  if (newTargetId == null) {
    return null;
  }
  return PointBinding(
    elementId: newTargetId,
    focus: binding.focus,
    gap: binding.gap,
    fixedPoint: binding.fixedPoint,
    unknownProperties: binding.unknownProperties,
  );
}
