import '../model/excalidraw_element.dart';
import '../z_order/fractional_index.dart';
import '../z_order/z_order.dart';
import 'sync_delta.dart';

/// Returns `true` when [remote] must be discarded in favor of [local].
///
/// Precedence rules (matching Excalidraw `v0.18.1` and
/// `docs/sync-delta-spec.md` §5):
/// 1. If `local.id` is listed in [activeLocalElementIds], keep [local] so
///    in-progress local edits (text editing, active gesture, new element) are
///    never overwritten mid-interaction.
/// 2. Higher `version` wins (`local.version > remote.version` keeps [local]).
/// 3. On equal `version`, **lower** `versionNonce` wins
///    (`local.versionNonce <= remote.versionNonce` keeps [local]; exact
///    equality is an idempotent no-op).
bool shouldDiscardRemoteElement(
  ExcalidrawElement local,
  ExcalidrawElement remote, {
  Set<String> activeLocalElementIds = const <String>{},
}) {
  if (activeLocalElementIds.contains(local.id)) {
    return true;
  }
  if (local.version > remote.version) {
    return true;
  }
  if (local.version == remote.version) {
    if (local.versionNonce < remote.versionNonce) {
      return true;
    }
    if (local.versionNonce > remote.versionNonce) {
      return false;
    }
    // Equal version and versionNonce: resolve divergent locally-repaired
    // fractional indices deterministically (prefer valid over invalid/missing,
    // then lexicographically smaller index) so peers converge on anti-entropy
    // sync without bumping version metadata.
    final localValid = isValidFractionalIndex(local.index);
    final remoteValid = isValidFractionalIndex(remote.index);
    if (localValid && !remoteValid) {
      return true;
    }
    if (!localValid && remoteValid) {
      return false;
    }
    if (localValid && remoteValid && local.index != remote.index) {
      return local.index!.compareTo(remote.index!) <= 0;
    }
    return true;
  }
  return false;
}

/// Orders [elements] deterministically by fractional `index` and repairs any
/// duplicate, missing, or invalid indices via [syncInvalidIndices].
///
/// Unlike [sortElementsByZOrder] (which skips sorting when any element lacks an
/// `index` and uses array position on ties), this function guarantees identical
/// z-order convergence across peers regardless of message arrival order:
/// 1. Elements with valid fractional indices come first, sorted by `index`
///    ascending (`String.compareTo`), tie-broken deterministically by `id`
///    ascending.
/// 2. Elements with missing or invalid fractional indices follow, sorted by
///    `id` ascending.
/// 3. [syncInvalidIndices] assigns strictly increasing valid keys only to the
///    conflicting/missing/invalid slots, leaving non-conflicting valid keys
///    untouched (without mutating `version`/`versionNonce`).
List<ExcalidrawElement> orderAndRepairFractionalIndices(
  List<ExcalidrawElement> elements,
) {
  if (elements.isEmpty) {
    return elements;
  }

  final valid = <ExcalidrawElement>[];
  final invalid = <ExcalidrawElement>[];
  for (final element in elements) {
    if (isValidFractionalIndex(element.index)) {
      valid.add(element);
    } else {
      invalid.add(element);
    }
  }

  valid.sort((a, b) {
    final byIndex = a.index!.compareTo(b.index!);
    return byIndex != 0 ? byIndex : a.id.compareTo(b.id);
  });
  invalid.sort((a, b) => a.id.compareTo(b.id));

  final ordered = invalid.isEmpty
      ? valid
      : <ExcalidrawElement>[...valid, ...invalid];
  return syncInvalidIndices(ordered);
}

/// Reconciles [localElements] with [remoteElements] deterministically.
///
/// - Elements present only in [localElements] are preserved.
/// - Elements present only in [remoteElements] are accepted (including
///   soft-deleted `isDeleted: true` tombstones so deleted elements do not
///   resurrect on later syncs).
/// - Duplicate `id`s within [remoteElements] are resolved using the same
///   [shouldDiscardRemoteElement] rule so ordering of remote duplicates cannot
///   produce stale state.
/// - Elements present in both are resolved by [shouldDiscardRemoteElement].
/// - When [sortAndRepairIndices] is `true` (the default), the merged list is
///   sorted deterministically and duplicate/invalid/missing fractional indices
///   are repaired via [orderAndRepairFractionalIndices] (`T4.04`).
List<ExcalidrawElement> reconcileElements(
  List<ExcalidrawElement> localElements,
  List<ExcalidrawElement> remoteElements, {
  Set<String> activeLocalElementIds = const <String>{},
  bool sortAndRepairIndices = true,
}) {
  final merged = <String, ExcalidrawElement>{};
  for (final element in localElements) {
    final existing = merged[element.id];
    if (existing == null || !shouldDiscardRemoteElement(existing, element)) {
      merged[element.id] = element;
    }
  }

  for (final remote in remoteElements) {
    final local = merged[remote.id];
    if (local == null) {
      merged[remote.id] = remote;
      continue;
    }
    if (!shouldDiscardRemoteElement(
      local,
      remote,
      activeLocalElementIds: activeLocalElementIds,
    )) {
      merged[remote.id] = remote;
    }
  }

  final result = merged.values.toList(growable: false);
  if (!sortAndRepairIndices) {
    return result;
  }
  return orderAndRepairFractionalIndices(result);
}

/// Reconciles [localElements] against a batch of incoming [MiDrawElementDelta]
/// entries.
List<ExcalidrawElement> reconcileDeltas(
  List<ExcalidrawElement> localElements,
  Iterable<MiDrawElementDelta> remoteDeltas, {
  Set<String> activeLocalElementIds = const <String>{},
  bool sortAndRepairIndices = true,
}) => reconcileElements(
  localElements,
  <ExcalidrawElement>[for (final delta in remoteDeltas) delta.element],
  activeLocalElementIds: activeLocalElementIds,
  sortAndRepairIndices: sortAndRepairIndices,
);
