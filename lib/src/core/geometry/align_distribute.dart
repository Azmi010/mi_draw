import '../group/groups.dart';
import '../model/excalidraw_element.dart';
import 'bounds.dart';
import 'element_bounds.dart';

/// Alignment mode for [computeAlignDeltas].
enum ElementAlignment {
  /// Align left edges (`minX`) to the common left edge.
  left,

  /// Align horizontal centers (`center.x`) to the common horizontal center.
  centerHorizontal,

  /// Align right edges (`maxX`) to the common right edge.
  right,

  /// Align top edges (`minY`) to the common top edge.
  top,

  /// Align vertical centers (`center.y`) to the common vertical center.
  centerVertical,

  /// Align bottom edges (`maxY`) to the common bottom edge.
  bottom,
}

/// Distribution axis for [computeDistributeDeltas].
enum ElementDistribution {
  /// Distribute evenly along the X axis (equal horizontal gaps).
  horizontal,

  /// Distribute evenly along the Y axis (equal vertical gaps).
  vertical,
}

class _LogicalGroup {
  _LogicalGroup(this.elements, this.bounds);

  final List<ExcalidrawElement> elements;
  final Bounds bounds;
}

/// Groups [elements] by their outermost group (respecting [editingGroupId])
/// so grouped elements move together as a single rigid unit during align and
/// distribute operations.
List<_LogicalGroup> _buildLogicalGroups(
  List<ExcalidrawElement> elements, {
  String? editingGroupId,
}) {
  final buckets = <String, List<ExcalidrawElement>>{};
  final groups = <_LogicalGroup>[];

  for (final element in elements) {
    final groupId = getSelectedGroupIdOfElement(
      element,
      editingGroupId: editingGroupId,
    );
    if (groupId == null) {
      groups.add(
        _LogicalGroup(<ExcalidrawElement>[element], getElementBounds(element)),
      );
    } else {
      (buckets[groupId] ??= <ExcalidrawElement>[]).add(element);
    }
  }

  for (final members in buckets.values) {
    groups.add(_LogicalGroup(members, getCommonBounds(members)));
  }

  return groups;
}

/// Computes `(dx, dy)` translation deltas for aligning [elements] according to
/// [alignment].
///
/// Elements sharing an outermost group (outside [editingGroupId]) are treated
/// as a single rigid unit so internal group geometry is preserved. Locked and
/// deleted elements are skipped. Returns an empty map when fewer than 2
/// logical items can be aligned.
Map<String, (double dx, double dy)> computeAlignDeltas(
  List<ExcalidrawElement> elements,
  ElementAlignment alignment, {
  String? editingGroupId,
}) {
  final active = <ExcalidrawElement>[
    for (final element in elements)
      if (!element.isDeleted && !element.locked) element,
  ];
  final logicalGroups = _buildLogicalGroups(
    active,
    editingGroupId: editingGroupId,
  );
  if (logicalGroups.length < 2) {
    return const <String, (double, double)>{};
  }

  var common = logicalGroups.first.bounds;
  for (var i = 1; i < logicalGroups.length; i++) {
    common = common.union(logicalGroups[i].bounds);
  }

  final deltas = <String, (double, double)>{};
  for (final group in logicalGroups) {
    final b = group.bounds;
    final (double dx, double dy) = switch (alignment) {
      ElementAlignment.left => (common.minX - b.minX, 0.0),
      ElementAlignment.centerHorizontal => (common.center.x - b.center.x, 0.0),
      ElementAlignment.right => (common.maxX - b.maxX, 0.0),
      ElementAlignment.top => (0.0, common.minY - b.minY),
      ElementAlignment.centerVertical => (0.0, common.center.y - b.center.y),
      ElementAlignment.bottom => (0.0, common.maxY - b.maxY),
    };
    if (dx.abs() < 1e-12 && dy.abs() < 1e-12) {
      continue;
    }
    for (final element in group.elements) {
      deltas[element.id] = (dx, dy);
    }
  }
  return deltas;
}

/// Computes `(dx, dy)` translation deltas to evenly distribute [elements]
/// along [distribution].
///
/// The first and last logical items (sorted by bounds center along the active
/// axis) remain stationary. Elements sharing an outermost group (outside
/// [editingGroupId]) are treated as a single rigid unit. Returns an empty map
/// when fewer than 3 logical items are available.
Map<String, (double dx, double dy)> computeDistributeDeltas(
  List<ExcalidrawElement> elements,
  ElementDistribution distribution, {
  String? editingGroupId,
}) {
  final active = <ExcalidrawElement>[
    for (final element in elements)
      if (!element.isDeleted && !element.locked) element,
  ];
  final logicalGroups = _buildLogicalGroups(
    active,
    editingGroupId: editingGroupId,
  );
  if (logicalGroups.length < 3) {
    return const <String, (double, double)>{};
  }

  final isHorizontal = distribution == ElementDistribution.horizontal;
  logicalGroups.sort((a, b) {
    final posA = isHorizontal ? a.bounds.center.x : a.bounds.center.y;
    final posB = isHorizontal ? b.bounds.center.x : b.bounds.center.y;
    return posA.compareTo(posB);
  });

  final first = logicalGroups.first.bounds;
  final last = logicalGroups.last.bounds;
  final startEdge = isHorizontal ? first.minX : first.minY;
  final endEdge = isHorizontal ? last.maxX : last.maxY;
  final totalSpan = endEdge - startEdge;

  var sumOfSizes = 0.0;
  for (final group in logicalGroups) {
    sumOfSizes += isHorizontal ? group.bounds.width : group.bounds.height;
  }

  final gap = (totalSpan - sumOfSizes) / (logicalGroups.length - 1);
  var cursor = startEdge + (isHorizontal ? first.width : first.height) + gap;

  final deltas = <String, (double, double)>{};
  for (var i = 1; i < logicalGroups.length - 1; i++) {
    final group = logicalGroups[i];
    final b = group.bounds;
    final dx = isHorizontal ? cursor - b.minX : 0.0;
    final dy = isHorizontal ? 0.0 : cursor - b.minY;
    if (dx.abs() >= 1e-12 || dy.abs() >= 1e-12) {
      for (final element in group.elements) {
        deltas[element.id] = (dx, dy);
      }
    }
    cursor += (isHorizontal ? b.width : b.height) + gap;
  }
  return deltas;
}
