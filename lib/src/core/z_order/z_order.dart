import '../geometry/element_bounds.dart';
import '../model/excalidraw_element.dart';
import '../model/special_elements.dart';
import 'fractional_index.dart';

/// Z-order reordering actions matching Excalidraw's layer operations.
enum ZOrderAction {
  /// Moves elements behind all other elements (lowest z-index).
  sendToBack,

  /// Moves elements one slot backward (lower z-index).
  sendBackward,

  /// Moves elements one slot forward (higher z-index).
  bringForward,

  /// Moves elements in front of all other elements (highest z-index).
  bringToFront,
}

/// Returns [elements] ordered by Excalidraw fractional `index` (stable on
/// ties).
///
/// Fast-paths in $O(N)$ with zero allocations when [elements] are already
/// ordered or when any element lacks an `index`.
List<T> sortElementsByZOrder<T extends ExcalidrawElement>(List<T> elements) {
  if (elements.length <= 1) {
    return elements;
  }
  final firstIndex = elements.first.index;
  if (firstIndex == null) {
    return elements;
  }
  var prevIndex = firstIndex;
  var alreadyOrdered = true;
  for (var i = 1; i < elements.length; i++) {
    final idx = elements[i].index;
    if (idx == null) {
      return elements;
    }
    if (alreadyOrdered && prevIndex.compareTo(idx) > 0) {
      alreadyOrdered = false;
    }
    prevIndex = idx;
  }
  if (alreadyOrdered) {
    return elements;
  }

  final ordered = <(int, T)>[
    for (var i = 0; i < elements.length; i++) (i, elements[i]),
  ];
  return (ordered..sort((a, b) {
        final byIndex = a.$2.index!.compareTo(b.$2.index!);
        return byIndex != 0 ? byIndex : a.$1.compareTo(b.$1);
      }))
      .map((entry) => entry.$2)
      .toList();
}

/// Result of a [computeZOrderChange] operation.
class ZOrderResult {
  /// Creates a [ZOrderResult].
  const ZOrderResult({required this.elements, required this.changedIds});

  /// Reordered element list with updated fractional `index` values.
  final List<ExcalidrawElement> elements;

  /// IDs of elements whose fractional `index` changed.
  final Set<String> changedIds;

  /// Whether any element changed order or `index`.
  bool get hasChanges => changedIds.isNotEmpty;
}

/// Ensures every element in [elements] has a valid, strictly increasing
/// fractional `index` matching the current z-order.
///
/// Elements that already form a strictly increasing sequence of valid keys are
/// left untouched. Only missing, invalid, or out-of-order keys are replaced.
List<ExcalidrawElement> syncInvalidIndices(List<ExcalidrawElement> elements) {
  if (elements.isEmpty) {
    return elements;
  }
  final result = List<ExcalidrawElement>.from(elements);
  var changed = false;

  var i = 0;
  while (i < result.length) {
    final prevKey = i > 0 ? result[i - 1].index : null;
    final currKey = result[i].index;
    final currValid =
        isValidFractionalIndex(currKey) &&
        (prevKey == null || prevKey.compareTo(currKey!) < 0);
    if (currValid) {
      i++;
      continue;
    }

    // Find the next element with a valid key strictly greater than prevKey.
    var nextValidIdx = i + 1;
    while (nextValidIdx < result.length) {
      final candidate = result[nextValidIdx].index;
      if (isValidFractionalIndex(candidate) &&
          (prevKey == null || prevKey.compareTo(candidate!) < 0)) {
        break;
      }
      nextValidIdx++;
    }
    final nextKey = nextValidIdx < result.length
        ? result[nextValidIdx].index
        : null;
    final count = nextValidIdx - i;
    final newKeys = generateNKeysBetween(prevKey, nextKey, count);
    for (var j = 0; j < count; j++) {
      result[i + j] = result[i + j].copyWithIndex(newKeys[j]);
    }
    changed = true;
    i = nextValidIdx;
  }

  return changed ? result : elements;
}

/// Computes the new element list and fractional `index` values after applying
/// [action] to [targetIds] in [elements].
///
/// Soft-deleted elements remain in place; active elements are sorted by
/// fractional `index` first, reordered while preserving relative order within
/// [targetIds], and only elements whose `index` changes are reported in
/// [ZOrderResult.changedIds].
ZOrderResult computeZOrderChange(
  List<ExcalidrawElement> elements,
  Set<String> targetIds,
  ZOrderAction action,
) {
  if (elements.length <= 1 || targetIds.isEmpty) {
    return ZOrderResult(elements: elements, changedIds: const <String>{});
  }

  // Work on the current visual z-order with valid strictly-increasing keys.
  final sorted = syncInvalidIndices(sortElementsByZOrder(elements));
  final activeIds = <String>{
    for (final element in sorted)
      if (!element.isDeleted && targetIds.contains(element.id)) element.id,
  };
  if (activeIds.isEmpty) {
    return ZOrderResult(elements: elements, changedIds: const <String>{});
  }

  // Compute the desired ordering of the list.
  final reordered = switch (action) {
    ZOrderAction.sendToBack => _moveToBack(sorted, activeIds),
    ZOrderAction.bringToFront => _moveToFront(sorted, activeIds),
    ZOrderAction.sendBackward => _moveBackwardOne(sorted, activeIds),
    ZOrderAction.bringForward => _moveForwardOne(sorted, activeIds),
  };

  if (_sameIdOrder(sorted, reordered)) {
    return ZOrderResult(elements: elements, changedIds: const <String>{});
  }

  // Assign minimal fractional indices only to elements that moved.
  final movedSet = _findMovedIds(sorted, reordered);
  final nextElements = _assignMinimalIndices(reordered, movedSet);

  final originalById = <String, ExcalidrawElement>{
    for (final element in elements) element.id: element,
  };
  final changedIds = <String>{};
  for (final element in nextElements) {
    final original = originalById[element.id];
    if (original == null || original.index != element.index) {
      changedIds.add(element.id);
    }
  }

  return ZOrderResult(elements: nextElements, changedIds: changedIds);
}

List<ExcalidrawElement> _moveToBack(
  List<ExcalidrawElement> elements,
  Set<String> targetIds,
) {
  final targets = <ExcalidrawElement>[];
  final others = <ExcalidrawElement>[];
  for (final el in elements) {
    if (targetIds.contains(el.id)) {
      targets.add(el);
    } else {
      others.add(el);
    }
  }
  return <ExcalidrawElement>[...targets, ...others];
}

List<ExcalidrawElement> _moveToFront(
  List<ExcalidrawElement> elements,
  Set<String> targetIds,
) {
  final targets = <ExcalidrawElement>[];
  final others = <ExcalidrawElement>[];
  for (final el in elements) {
    if (targetIds.contains(el.id)) {
      targets.add(el);
    } else {
      others.add(el);
    }
  }
  return <ExcalidrawElement>[...others, ...targets];
}

List<ExcalidrawElement> _moveBackwardOne(
  List<ExcalidrawElement> elements,
  Set<String> targetIds,
) {
  final list = List<ExcalidrawElement>.from(elements);
  for (var i = 1; i < list.length; i++) {
    final item = list[i];
    if (!targetIds.contains(item.id) || item.isDeleted) {
      continue;
    }
    final itemBounds = getElementBounds(item);
    int? overlappingPrev;
    int? fallbackPrev;
    for (var prev = i - 1; prev >= 0; prev--) {
      final candidate = list[prev];
      if (candidate.isDeleted || targetIds.contains(candidate.id)) {
        continue;
      }
      fallbackPrev ??= prev;
      if (getElementBounds(candidate).intersects(itemBounds)) {
        overlappingPrev = prev;
        break;
      }
    }
    final dest = overlappingPrev ?? fallbackPrev;
    if (dest != null) {
      list
        ..removeAt(i)
        ..insert(dest, item);
    }
  }
  return list;
}

List<ExcalidrawElement> _moveForwardOne(
  List<ExcalidrawElement> elements,
  Set<String> targetIds,
) {
  final list = List<ExcalidrawElement>.from(elements);
  for (var i = list.length - 2; i >= 0; i--) {
    final item = list[i];
    if (!targetIds.contains(item.id) || item.isDeleted) {
      continue;
    }
    final itemBounds = getElementBounds(item);
    int? overlappingNext;
    int? fallbackNext;
    for (var next = i + 1; next < list.length; next++) {
      final candidate = list[next];
      if (candidate.isDeleted || targetIds.contains(candidate.id)) {
        continue;
      }
      // Never push a container shape in front of its own bound label text.
      if (candidate is ExcalidrawTextElement &&
          candidate.containerId == item.id) {
        continue;
      }
      fallbackNext ??= next;
      if (getElementBounds(candidate).intersects(itemBounds)) {
        overlappingNext = next;
        break;
      }
    }
    final dest = overlappingNext ?? fallbackNext;
    if (dest != null) {
      list
        ..removeAt(i)
        ..insert(dest, item);
    }
  }
  return list;
}

bool _sameIdOrder(List<ExcalidrawElement> a, List<ExcalidrawElement> b) {
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i].id != b[i].id) {
      return false;
    }
  }
  return true;
}

/// Identifies the minimal set of elements whose relative order changed (those
/// not in the longest common subsequence of [before] and [after]).
Set<String> _findMovedIds(
  List<ExcalidrawElement> before,
  List<ExcalidrawElement> after,
) {
  final beforePos = <String, int>{
    for (var i = 0; i < before.length; i++) before[i].id: i,
  };
  final seq = <int>[for (final el in after) beforePos[el.id]!];
  final keptIndices = _longestIncreasingSubsequenceIndices(seq);
  final keptPosSet = keptIndices.toSet();
  return <String>{
    for (var i = 0; i < after.length; i++)
      if (!keptPosSet.contains(i)) after[i].id,
  };
}

List<int> _longestIncreasingSubsequenceIndices(List<int> values) {
  if (values.isEmpty) {
    return const <int>[];
  }
  final n = values.length;
  final prev = List<int>.filled(n, -1);
  final tails = <int>[]; // stores indices into `values`

  for (var i = 0; i < n; i++) {
    var lo = 0;
    var hi = tails.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (values[tails[mid]] < values[i]) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo > 0) {
      prev[i] = tails[lo - 1];
    }
    if (lo == tails.length) {
      tails.add(i);
    } else {
      tails[lo] = i;
    }
  }

  final lis = <int>[];
  for (var k = tails.last; k >= 0; k = prev[k]) {
    lis.add(k);
  }
  return lis.reversed.toList();
}

List<ExcalidrawElement> _assignMinimalIndices(
  List<ExcalidrawElement> reordered,
  Set<String> movedIds,
) {
  final result = List<ExcalidrawElement>.from(reordered);
  var i = 0;
  while (i < result.length) {
    if (!movedIds.contains(result[i].id)) {
      i++;
      continue;
    }
    final start = i;
    while (i < result.length && movedIds.contains(result[i].id)) {
      i++;
    }
    final end = i; // exclusive
    final prevKey = start > 0 ? result[start - 1].index : null;
    final nextKey = end < result.length ? result[end].index : null;
    final newKeys = generateNKeysBetween(prevKey, nextKey, end - start);
    for (var j = 0; j < newKeys.length; j++) {
      result[start + j] = result[start + j].copyWithIndex(newKeys[j]);
    }
  }
  return result;
}
