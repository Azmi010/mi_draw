// History constructor uses private fields for optional test overrides while
// keeping named parameters public.
// ignore_for_file: prefer_initializing_formals

import 'dart:collection';
import 'dart:math' as math;

import '../model/excalidraw_element.dart';
import 'app_state_change.dart';
import 'elements_change.dart';
import 'store.dart';

/// A single undoable/redoable entry pairing an [AppStateChange] with an
/// [ElementsChange].
class HistoryEntry {
  /// Creates a [HistoryEntry].
  const HistoryEntry(this.appStateChange, this.elementsChange);

  /// App-state delta for this entry.
  final AppStateChange appStateChange;

  /// Element-level delta for this entry.
  final ElementsChange elementsChange;

  /// Whether both [appStateChange] and [elementsChange] are empty.
  bool get isEmpty => appStateChange.isEmpty && elementsChange.isEmpty;

  /// Returns the inverse [HistoryEntry].
  HistoryEntry inverse() =>
      HistoryEntry(appStateChange.inverse(), elementsChange.inverse());

  /// Refreshes [elementsChange] against the latest [elements] map before
  /// pushing onto the opposite stack.
  HistoryEntry applyLatestChanges(Map<String, ExcalidrawElement> elements) =>
      HistoryEntry(appStateChange, elementsChange.applyLatestChanges(elements));

  /// Applies this entry to [elements] and [appState], returning
  /// `(nextElements, nextAppState, containsVisibleChange)`.
  (Map<String, ExcalidrawElement>, ObservedAppState, bool) applyTo(
    Map<String, ExcalidrawElement> elements,
    ObservedAppState appState,
    StoreSnapshot snapshot, {
    math.Random? random,
    int Function()? now,
  }) {
    final (nextElements, elVisible) = elementsChange.applyTo(
      elements,
      snapshot.elements,
      random: random,
      now: now,
    );
    final (nextAppState, appVisible) = appStateChange.applyTo(
      appState,
      nextElements,
    );
    return (nextElements, nextAppState, elVisible || appVisible);
  }
}

/// Result returned by [History.undo] or [History.redo].
class HistoryResult {
  /// Creates a [HistoryResult].
  HistoryResult({
    required List<ExcalidrawElement> elements,
    required this.appState,
  }) : elements = List<ExcalidrawElement>.unmodifiable(elements);

  /// Updated ordered list of scene elements after undo/redo.
  final List<ExcalidrawElement> elements;

  /// Updated [ObservedAppState] after undo/redo.
  final ObservedAppState appState;
}

/// Undo/redo history stack compatible with multiplayer delta reconciliation.
class History {
  /// Creates a [History] manager with optional deterministic [random] and
  /// [now] overrides for testing.
  History({math.Random? random, int Function()? now})
    : _random = random,
      _now = now;

  final math.Random? _random;
  final int Function()? _now;

  final List<HistoryEntry> _undoStack = <HistoryEntry>[];
  final List<HistoryEntry> _redoStack = <HistoryEntry>[];

  /// Unmodifiable view of the undo stack (oldest first, next-to-undo last).
  List<HistoryEntry> get undoStack =>
      List<HistoryEntry>.unmodifiable(_undoStack);

  /// Unmodifiable view of the redo stack (oldest first, next-to-redo last).
  List<HistoryEntry> get redoStack =>
      List<HistoryEntry>.unmodifiable(_redoStack);

  /// Whether there are no entries available to undo.
  bool get isUndoStackEmpty => _undoStack.isEmpty;

  /// Whether there are no entries available to redo.
  bool get isRedoStackEmpty => _redoStack.isEmpty;

  /// Whether at least one entry can be undone.
  bool get canUndo => _undoStack.isNotEmpty;

  /// Whether at least one entry can be redone.
  bool get canRedo => _redoStack.isNotEmpty;

  /// Records a forward [elementsChange] and [appStateChange] onto the undo
  /// stack (storing its inverse).
  ///
  /// Clears [redoStack] only when [elementsChange] is non-empty, preserving
  /// redo history across standalone selection/app-state changes.
  void record(ElementsChange elementsChange, AppStateChange appStateChange) {
    final entry = HistoryEntry(appStateChange, elementsChange);
    if (!entry.isEmpty) {
      _undoStack.add(entry.inverse());
      if (entry.elementsChange.isNotEmpty) {
        _redoStack.clear();
      }
    }
  }

  /// Clears both undo and redo stacks.
  void clear() {
    _undoStack.clear();
    _redoStack.clear();
  }

  /// Undoes the most recent visible history entry, returning `null` if
  /// [isUndoStackEmpty].
  HistoryResult? undo(
    Iterable<ExcalidrawElement> elements,
    ObservedAppState appState,
    StoreSnapshot snapshot,
  ) => _perform(elements, appState, snapshot, _undoStack, _redoStack);

  /// Redoes the most recent undone visible history entry, returning `null` if
  /// [isRedoStackEmpty].
  HistoryResult? redo(
    Iterable<ExcalidrawElement> elements,
    ObservedAppState appState,
    StoreSnapshot snapshot,
  ) => _perform(elements, appState, snapshot, _redoStack, _undoStack);

  HistoryResult? _perform(
    Iterable<ExcalidrawElement> elements,
    ObservedAppState appState,
    StoreSnapshot snapshot,
    List<HistoryEntry> popStack,
    List<HistoryEntry> pushStack,
  ) {
    if (popStack.isEmpty) {
      return null;
    }

    final initialMap = LinkedHashMap<String, ExcalidrawElement>.fromEntries(
      elements.map((element) => MapEntry(element.id, element)),
    );
    var nextElements = Map<String, ExcalidrawElement>.of(initialMap);
    var nextAppState = appState;

    while (popStack.isNotEmpty) {
      final entry = popStack.removeLast();
      final (els, app, visible) = entry.applyTo(
        nextElements,
        nextAppState,
        snapshot,
        random: _random,
        now: _now,
      );
      nextElements = els;
      nextAppState = app;
      pushStack.add(entry.inverse().applyLatestChanges(initialMap));
      if (visible) {
        break;
      }
    }

    return HistoryResult(
      elements: nextElements.values.toList(),
      appState: nextAppState,
    );
  }
}
