import '../model/json_utils.dart';

/// Immutable property-level delta storing [deleted] (previous) and [inserted]
/// (next) values for a single element or object.
class PropDelta {
  /// Creates a [PropDelta] with [deleted] and [inserted] property maps.
  PropDelta(Map<String, Object?> deleted, Map<String, Object?> inserted)
    : deleted = deepFreezeJsonMap(deleted),
      inserted = deepFreezeJsonMap(inserted);

  /// Property values before the change.
  final Map<String, Object?> deleted;

  /// Property values after the change.
  final Map<String, Object?> inserted;

  /// Whether both [deleted] and [inserted] are empty.
  bool get isEmpty => deleted.isEmpty && inserted.isEmpty;

  /// Whether at least one property changed.
  bool get isNotEmpty => !isEmpty;

  /// Returns the inverse delta by swapping [deleted] and [inserted].
  PropDelta inverse() => PropDelta(inserted, deleted);

  /// Calculates a property-level delta between [prev] and [next], ignoring any
  /// key present in [stripKeys].
  ///
  /// Array properties whose items are maps with `'id'` (such as
  /// `boundElements`) are diffed by item `'id'` so concurrent additions from
  /// remote peers do not clobber each other on undo/redo.
  static PropDelta calculate(
    Map<String, Object?> prev,
    Map<String, Object?> next, {
    Set<String> stripKeys = const <String>{},
  }) {
    final del = <String, Object?>{};
    final ins = <String, Object?>{};
    final keys = <String>{...prev.keys, ...next.keys};

    for (final key in keys) {
      if (stripKeys.contains(key)) {
        continue;
      }
      final prevValue = prev[key];
      final nextValue = next[key];
      if (deepEqualsJsonValue(prevValue, nextValue)) {
        continue;
      }

      if (key == 'boundElements' &&
          _isIdKeyedMapListOrNull(prevValue) &&
          _isIdKeyedMapListOrNull(nextValue)) {
        final (delList, insList) = diffIdKeyedArray(
          _asMapList(prevValue),
          _asMapList(nextValue),
        );
        if (delList.isNotEmpty || insList.isNotEmpty) {
          del[key] = delList;
          ins[key] = insList;
        }
        continue;
      }

      del[key] = prevValue;
      ins[key] = nextValue;
    }

    return PropDelta(del, ins);
  }

  /// Diffs two lists of JSON maps keyed by `'id'`.
  ///
  /// Returns `(deletedItems, insertedItems)` containing only items added,
  /// removed, or modified by `'id'`.
  static (List<Map<String, Object?>>, List<Map<String, Object?>>)
  diffIdKeyedArray(
    List<Map<String, Object?>> prev,
    List<Map<String, Object?>> next,
  ) {
    final prevById = <String, Map<String, Object?>>{};
    for (final item in prev) {
      final id = item['id'];
      if (id is String) {
        prevById[id] = item;
      }
    }

    final nextById = <String, Map<String, Object?>>{};
    for (final item in next) {
      final id = item['id'];
      if (id is String) {
        nextById[id] = item;
      }
    }

    final deletedItems = <Map<String, Object?>>[];
    for (final entry in prevById.entries) {
      final nextItem = nextById[entry.key];
      if (nextItem == null || !deepEqualsJsonValue(entry.value, nextItem)) {
        deletedItems.add(entry.value);
      }
    }

    final insertedItems = <Map<String, Object?>>[];
    for (final entry in nextById.entries) {
      final prevItem = prevById[entry.key];
      if (prevItem == null || !deepEqualsJsonValue(prevItem, entry.value)) {
        insertedItems.add(entry.value);
      }
    }

    return (deletedItems, insertedItems);
  }

  /// Applies an ID-keyed array diff (`deletedItems` removed, `insertedItems`
  /// added/updated) onto [current], preserving unrelated concurrent items.
  static List<Map<String, Object?>> mergeIdKeyedArray(
    List<Map<String, Object?>> current,
    List<Map<String, Object?>> deletedItems,
    List<Map<String, Object?>> insertedItems,
  ) {
    final removedIds = <String>{
      for (final item in deletedItems)
        if (item['id'] case final String id) id,
    };
    final insertedById = <String, Map<String, Object?>>{};
    for (final item in insertedItems) {
      final id = item['id'];
      if (id is String) {
        insertedById[id] = item;
      }
    }

    final merged = <Map<String, Object?>>[];
    final seenIds = <String>{};
    for (final item in current) {
      final id = item['id'];
      if (id is String) {
        final replacement = insertedById[id];
        if (replacement != null) {
          merged.add(replacement);
          seenIds.add(id);
        } else if (!removedIds.contains(id)) {
          merged.add(item);
          seenIds.add(id);
        }
      } else {
        merged.add(item);
      }
    }

    for (final entry in insertedById.entries) {
      if (!seenIds.contains(entry.key)) {
        merged.add(entry.value);
      }
    }

    return merged;
  }

  static bool _isIdKeyedMapListOrNull(Object? value) {
    if (value == null) {
      return true;
    }
    if (value is! List) {
      return false;
    }
    for (final item in value) {
      if (item is! Map || item['id'] is! String) {
        return false;
      }
    }
    return true;
  }

  static List<Map<String, Object?>> _asMapList(Object? value) {
    if (value is! List) {
      return const <Map<String, Object?>>[];
    }
    return <Map<String, Object?>>[
      for (final item in value)
        if (item is Map) item.map((k, v) => MapEntry(k.toString(), v)),
    ];
  }
}
