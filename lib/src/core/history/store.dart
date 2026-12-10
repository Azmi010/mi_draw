import 'dart:collection';

import '../model/excalidraw_element.dart';
import 'app_state_change.dart';
import 'elements_change.dart';

/// Structural snapshot of elements and [ObservedAppState] held by [Store].
class StoreSnapshot {
  /// Creates a [StoreSnapshot].
  StoreSnapshot(Map<String, ExcalidrawElement> elements, this.appState)
    : elements = Map<String, ExcalidrawElement>.unmodifiable(elements);

  /// An empty [StoreSnapshot].
  factory StoreSnapshot.empty() =>
      StoreSnapshot(const <String, ExcalidrawElement>{}, ObservedAppState());

  /// Snapshot elements keyed by `id`, sharing unchanged element references.
  final Map<String, ExcalidrawElement> elements;

  /// Snapshot of observed application/editor state.
  final ObservedAppState appState;
}

/// Increment emitted by [Store.captureIncrement] when elements or app state
/// change.
class StoreIncrement {
  /// Creates a [StoreIncrement].
  const StoreIncrement(this.elementsChange, this.appStateChange);

  /// Element-level delta for this increment.
  final ElementsChange elementsChange;

  /// App-state-level delta for this increment.
  final AppStateChange appStateChange;

  /// Whether both [elementsChange] and [appStateChange] are empty.
  bool get isEmpty => elementsChange.isEmpty && appStateChange.isEmpty;
}

/// Callback invoked when [Store.captureIncrement] detects a non-empty change.
typedef StoreIncrementListener = void Function(StoreIncrement increment);

/// Structural snapshot store that diffs scene elements in $O(N)$ by
/// `versionNonce` and feeds [History] and change listeners.
class Store {
  /// Creates a [Store], optionally initialized with [initialSnapshot].
  Store({StoreSnapshot? initialSnapshot})
    : _snapshot = initialSnapshot ?? StoreSnapshot.empty();

  StoreSnapshot _snapshot;
  final List<StoreIncrementListener> _listeners = <StoreIncrementListener>[];

  /// Current [StoreSnapshot].
  StoreSnapshot get snapshot => _snapshot;

  /// Registers a [listener] for [StoreIncrement] notifications.
  void addListener(StoreIncrementListener listener) {
    _listeners.add(listener);
  }

  /// Removes a previously registered [listener].
  void removeListener(StoreIncrementListener listener) {
    _listeners.remove(listener);
  }

  /// Computes deltas between [snapshot] and `(nextElements, nextAppState)`,
  /// notifies listeners if non-empty, and updates [snapshot].
  void captureIncrement(
    Iterable<ExcalidrawElement> nextElements,
    ObservedAppState nextAppState,
  ) {
    final nextMap = _toElementMap(nextElements);
    final clonedElements = _cloneElementsSnapshot(_snapshot.elements, nextMap);
    final elChange = ElementsChange.calculate(
      _snapshot.elements,
      clonedElements,
    );
    final appChange = AppStateChange.calculate(
      _snapshot.appState,
      nextAppState,
    );

    if (elChange.isNotEmpty || appChange.isNotEmpty) {
      final increment = StoreIncrement(elChange, appChange);
      for (final listener in List<StoreIncrementListener>.of(_listeners)) {
        listener(increment);
      }
    }
    _snapshot = StoreSnapshot(clonedElements, nextAppState);
  }

  /// Updates [snapshot] without emitting a [StoreIncrement] (used for
  /// `CaptureUpdateAction.never` and post-undo/redo snapshot synchronization).
  void updateSnapshot(
    Iterable<ExcalidrawElement> nextElements,
    ObservedAppState nextAppState,
  ) {
    final nextMap = _toElementMap(nextElements);
    final clonedElements = _cloneElementsSnapshot(_snapshot.elements, nextMap);
    _snapshot = StoreSnapshot(clonedElements, nextAppState);
  }

  /// Protects uncommitted local edits (such as an in-progress drag) when a
  /// remote update reconciles the scene:
  /// - Newly created uncommitted elements (`snapshot` has `null`) are excluded
  ///   from the committed snapshot.
  /// - Locally mutated uncommitted elements (`snapshot.version < prev.version`)
  ///   keep the committed `snapshot` version in the store snapshot.
  Map<String, ExcalidrawElement> filterUncomittedElements(
    Map<String, ExcalidrawElement> prevSceneElements,
    Map<String, ExcalidrawElement> nextReconciledElements,
  ) {
    final out = LinkedHashMap<String, ExcalidrawElement>.from(
      nextReconciledElements,
    );
    for (final entry in prevSceneElements.entries) {
      final id = entry.key;
      if (!out.containsKey(id)) {
        continue;
      }
      final snapEl = _snapshot.elements[id];
      if (snapEl == null) {
        out.remove(id);
      } else if (snapEl.version < entry.value.version) {
        out[id] = snapEl;
      }
    }
    return out;
  }

  static Map<String, ExcalidrawElement> _toElementMap(
    Iterable<ExcalidrawElement> elements,
  ) {
    final map = <String, ExcalidrawElement>{};
    for (final element in elements) {
      map[element.id] = element;
    }
    return map;
  }

  static Map<String, ExcalidrawElement> _cloneElementsSnapshot(
    Map<String, ExcalidrawElement> prev,
    Map<String, ExcalidrawElement> next,
  ) {
    final out = <String, ExcalidrawElement>{};

    // Preserve disappeared elements as soft-deleted in the snapshot so undo
    // can still restore them.
    for (final entry in prev.entries) {
      if (!next.containsKey(entry.key)) {
        out[entry.key] = entry.value.isDeleted
            ? entry.value
            : entry.value.copyWithVersion(isDeleted: true);
      } else {
        out[entry.key] = entry.value;
      }
    }

    // Structural sharing: reuse unchanged element references when versionNonce
    // matches.
    for (final entry in next.entries) {
      final prevEl = out[entry.key];
      if (prevEl == null || prevEl.versionNonce != entry.value.versionNonce) {
        out[entry.key] = entry.value;
      }
    }

    return out;
  }
}
