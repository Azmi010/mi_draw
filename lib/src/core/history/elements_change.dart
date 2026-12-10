import 'dart:collection';
import 'dart:math' as math;

import '../model/element_mutation.dart';
import '../model/excalidraw_element.dart';
import '../model/json_utils.dart';
import 'delta.dart';

/// Property-level change set across scene elements, partitioned into
/// [added], [removed], and [updated] element deltas.
class ElementsChange {
  ElementsChange._(
    Map<String, PropDelta> added,
    Map<String, PropDelta> removed,
    Map<String, PropDelta> updated,
  ) : added = Map<String, PropDelta>.unmodifiable(added),
      removed = Map<String, PropDelta>.unmodifiable(removed),
      updated = Map<String, PropDelta>.unmodifiable(updated);

  /// An empty [ElementsChange] with no element deltas.
  factory ElementsChange.empty() => ElementsChange._(
    const <String, PropDelta>{},
    const <String, PropDelta>{},
    const <String, PropDelta>{},
  );

  /// Element properties ignored when calculating undo/redo property deltas.
  ///
  /// These metadata fields are re-minted on apply so peers accept undone edits.
  static const Set<String> strippedProps = <String>{
    'id',
    'updated',
    'version',
    'versionNonce',
    'seed',
  };

  /// Elements newly added or restored (`deleted.isDeleted == true` and
  /// `inserted.isDeleted != true`).
  final Map<String, PropDelta> added;

  /// Elements soft-deleted (`deleted.isDeleted != true` and
  /// `inserted.isDeleted == true`).
  final Map<String, PropDelta> removed;

  /// Elements modified while keeping the same deletion state.
  final Map<String, PropDelta> updated;

  /// Whether there are no element deltas in [added], [removed], or [updated].
  bool get isEmpty => added.isEmpty && removed.isEmpty && updated.isEmpty;

  /// Whether at least one element delta exists.
  bool get isNotEmpty => !isEmpty;

  /// Creates an [ElementsChange], optionally redistributing deltas across
  /// [added], [removed], and [updated] based on `isDeleted` transitions.
  static ElementsChange create(
    Map<String, PropDelta> added,
    Map<String, PropDelta> removed,
    Map<String, PropDelta> updated, {
    bool shouldRedistribute = false,
  }) {
    if (!shouldRedistribute) {
      return ElementsChange._(added, removed, updated);
    }

    final nextAdded = <String, PropDelta>{};
    final nextRemoved = <String, PropDelta>{};
    final nextUpdated = <String, PropDelta>{};

    for (final map in <Map<String, PropDelta>>[added, removed, updated]) {
      for (final entry in map.entries) {
        final delta = entry.value;
        final wasDeleted = delta.deleted['isDeleted'] == true;
        final isNowDeleted = delta.inserted['isDeleted'] == true;
        if (wasDeleted && !isNowDeleted) {
          nextAdded[entry.key] = delta;
        } else if (!wasDeleted && isNowDeleted) {
          nextRemoved[entry.key] = delta;
        } else {
          nextUpdated[entry.key] = delta;
        }
      }
    }

    return ElementsChange._(nextAdded, nextRemoved, nextUpdated);
  }

  /// Calculates an [ElementsChange] between [prev] and [next] element maps
  /// using `versionNonce` fast-path comparison.
  static ElementsChange calculate(
    Map<String, ExcalidrawElement> prev,
    Map<String, ExcalidrawElement> next,
  ) {
    final added = <String, PropDelta>{};
    final removed = <String, PropDelta>{};
    final updated = <String, PropDelta>{};

    for (final prevEl in prev.values) {
      if (!next.containsKey(prevEl.id)) {
        final del = Map<String, Object?>.from(prevEl.toJson())
          ..removeWhere((key, _) => strippedProps.contains(key));
        del['isDeleted'] = false;
        removed[prevEl.id] = PropDelta(del, const <String, Object?>{
          'isDeleted': true,
        });
      }
    }

    for (final nextEl in next.values) {
      final prevEl = prev[nextEl.id];
      if (prevEl == null) {
        final ins = Map<String, Object?>.from(nextEl.toJson())
          ..removeWhere((key, _) => strippedProps.contains(key));
        ins['isDeleted'] = false;
        added[nextEl.id] = PropDelta(const <String, Object?>{
          'isDeleted': true,
        }, ins);
        continue;
      }

      if (prevEl.versionNonce != nextEl.versionNonce ||
          prevEl.isDeleted != nextEl.isDeleted) {
        final delta = PropDelta.calculate(
          prevEl.toJson(),
          nextEl.toJson(),
          stripKeys: strippedProps,
        );
        if (prevEl.isDeleted != nextEl.isDeleted) {
          if (prevEl.isDeleted && !nextEl.isDeleted) {
            added[nextEl.id] = delta;
          } else {
            removed[nextEl.id] = delta;
          }
          continue;
        }
        if (delta.isNotEmpty) {
          updated[nextEl.id] = delta;
        }
      }
    }

    return ElementsChange.create(added, removed, updated);
  }

  /// Returns the inverse [ElementsChange] by swapping `added` <-> `removed`
  /// and inverting every [PropDelta].
  ElementsChange inverse() {
    Map<String, PropDelta> invertMap(Map<String, PropDelta> source) =>
        <String, PropDelta>{
          for (final entry in source.entries) entry.key: entry.value.inverse(),
        };

    return ElementsChange.create(
      invertMap(removed),
      invertMap(added),
      invertMap(updated),
    );
  }

  /// Refreshes `inserted` property values against [elements] (Figma-style
  /// multiplayer undo/redo) so pushing the inverse onto redo/undo captures the
  /// latest remote values instead of stale pre-remote values.
  ElementsChange applyLatestChanges(Map<String, ExcalidrawElement> elements) {
    Map<String, PropDelta> refresh(Map<String, PropDelta> source) {
      final out = <String, PropDelta>{};
      for (final entry in source.entries) {
        final existing = elements[entry.key];
        if (existing == null) {
          out[entry.key] = entry.value;
          continue;
        }
        final currentJson = existing.toJson();
        final nextInserted = <String, Object?>{};
        for (final key in entry.value.inserted.keys) {
          if (key == 'boundElements') {
            nextInserted[key] = _refreshBoundElements(
              entry.value.inserted[key],
              currentJson['boundElements'],
            );
          } else {
            nextInserted[key] = currentJson[key];
          }
        }
        out[entry.key] = PropDelta(entry.value.deleted, nextInserted);
      }
      return out;
    }

    return ElementsChange.create(
      refresh(added),
      refresh(removed),
      refresh(updated),
      shouldRedistribute: true,
    );
  }

  /// Applies this [ElementsChange] to [elements] (falling back to
  /// [snapshotElements] for elements no longer present in [elements]), minting
  /// fresh `version`, `versionNonce`, and `updated` metadata.
  ///
  /// Returns `(nextElementsMap, containsVisibleChange)`.
  (Map<String, ExcalidrawElement>, bool) applyTo(
    Map<String, ExcalidrawElement> elements,
    Map<String, ExcalidrawElement> snapshotElements, {
    math.Random? random,
    int Function()? now,
  }) {
    final next = LinkedHashMap<String, ExcalidrawElement>.from(elements);
    var visibleChange = false;

    void applyMap(Map<String, PropDelta> deltas) {
      for (final entry in deltas.entries) {
        final id = entry.key;
        final delta = entry.value;
        var element = next[id];
        if (element == null) {
          element = snapshotElements[id];
          if (element != null &&
              (delta.inserted['isDeleted'] == false ||
                  (delta.inserted['isDeleted'] != true &&
                      !element.isDeleted))) {
            visibleChange = true;
          }
        }
        if (element == null) {
          continue;
        }

        final curJson = element.toJson();
        if (!visibleChange) {
          visibleChange = _hasVisibleElementDelta(element, curJson, delta);
        }

        final mergedJson = Map<String, Object?>.from(curJson);
        for (final key in delta.inserted.keys) {
          if (key == 'id') {
            continue;
          }
          if (key == 'boundElements') {
            mergedJson[key] = _applyBoundElementsDelta(
              curJson['boundElements'],
              delta.deleted['boundElements'],
              delta.inserted['boundElements'],
            );
          } else {
            mergedJson[key] = deepCopyMutableJsonValue(delta.inserted[key]);
          }
        }

        final reconstructed = ExcalidrawElement.fromJson(mergedJson);
        next[id] = bumpElementVersion(
          reconstructed,
          version: element.version + 1,
          random: random,
          now: now,
        );
      }
    }

    applyMap(added);
    applyMap(removed);
    applyMap(updated);

    return (next, visibleChange);
  }

  static bool _hasVisibleElementDelta(
    ExcalidrawElement element,
    Map<String, Object?> curJson,
    PropDelta delta,
  ) {
    if (element.isDeleted && delta.inserted['isDeleted'] == false) {
      return true;
    }
    if (!element.isDeleted && delta.inserted['isDeleted'] == true) {
      return true;
    }
    if (!element.isDeleted) {
      for (final key in delta.inserted.keys) {
        if (key == 'index') {
          continue;
        }
        if (key == 'boundElements') {
          final merged = _applyBoundElementsDelta(
            curJson['boundElements'],
            delta.deleted['boundElements'],
            delta.inserted['boundElements'],
          );
          if (!deepEqualsJsonValue(curJson['boundElements'], merged)) {
            return true;
          }
          continue;
        }
        if (!deepEqualsJsonValue(curJson[key], delta.inserted[key])) {
          return true;
        }
      }
    }
    return false;
  }

  static Object? _refreshBoundElements(
    Object? storedInserted,
    Object? currentBound,
  ) {
    if (storedInserted is! List) {
      return currentBound;
    }
    final currentList = _asMapList(currentBound);
    final currentById = <String, Map<String, Object?>>{
      for (final item in currentList)
        if (item['id'] case final String id) id: item,
    };
    final refreshed = <Map<String, Object?>>[];
    for (final item in storedInserted) {
      if (item is Map) {
        final rawId = item['id'];
        if (rawId is String) {
          final latest = currentById[rawId];
          if (latest != null) {
            refreshed.add(latest);
          }
        }
      }
    }
    return refreshed;
  }

  static Object? _applyBoundElementsDelta(
    Object? currentBound,
    Object? deletedBound,
    Object? insertedBound,
  ) {
    if (deletedBound is! List && insertedBound is! List) {
      return deepCopyMutableJsonValue(insertedBound);
    }
    final merged = PropDelta.mergeIdKeyedArray(
      _asMapList(currentBound),
      _asMapList(deletedBound),
      _asMapList(insertedBound),
    );
    if (merged.isEmpty && currentBound == null && insertedBound == null) {
      return null;
    }
    return merged;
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
