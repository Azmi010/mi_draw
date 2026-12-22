// ObservedAppState is immutable (final fields + unmodifiable maps).
// ignore_for_file: avoid_equals_and_hash_code_on_mutable_classes

import 'dart:collection';

import '../model/app_state.dart';
import '../model/editor_state.dart';
import '../model/excalidraw_element.dart';
import '../model/json_utils.dart';

/// Subset of application/editor state tracked by [Store] and [History].
class ObservedAppState {
  /// Creates an [ObservedAppState].
  ObservedAppState({
    this.name,
    this.viewBackgroundColor = '#ffffff',
    Map<String, bool> selectedElementIds = const <String, bool>{},
    Map<String, bool> selectedGroupIds = const <String, bool>{},
  }) : selectedElementIds = Map<String, bool>.unmodifiable(selectedElementIds),
       selectedGroupIds = Map<String, bool>.unmodifiable(selectedGroupIds);

  /// Creates an [ObservedAppState] from [AppState] and [EditorState].
  factory ObservedAppState.fromStates({
    required AppState appState,
    required EditorState editorState,
    String? name,
  }) => ObservedAppState(
    name: name,
    viewBackgroundColor: appState.viewBackgroundColor,
    selectedElementIds: <String, bool>{
      for (final id in editorState.selectedElementIds) id: true,
    },
    selectedGroupIds: <String, bool>{
      for (final id in editorState.selectedGroupIds) id: true,
    },
  );

  /// Document name (if any).
  final String? name;

  /// Canvas background color string.
  final String viewBackgroundColor;

  /// Map of selected element IDs (`id -> true`).
  final Map<String, bool> selectedElementIds;

  /// Map of selected group IDs (`groupId -> true`).
  final Map<String, bool> selectedGroupIds;

  /// Converts this state to a plain map keyed by property name.
  Map<String, Object?> toMap() => <String, Object?>{
    'name': name,
    'viewBackgroundColor': viewBackgroundColor,
    'selectedElementIds': selectedElementIds,
    'selectedGroupIds': selectedGroupIds,
  };

  /// Returns a copy of this [ObservedAppState] with the given fields replaced.
  ObservedAppState copyWith({
    Object? name = _appStateUnset,
    String? viewBackgroundColor,
    Map<String, bool>? selectedElementIds,
    Map<String, bool>? selectedGroupIds,
  }) => ObservedAppState(
    name: identical(name, _appStateUnset) ? this.name : name as String?,
    viewBackgroundColor: viewBackgroundColor ?? this.viewBackgroundColor,
    selectedElementIds: selectedElementIds ?? this.selectedElementIds,
    selectedGroupIds: selectedGroupIds ?? this.selectedGroupIds,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ObservedAppState &&
          name == other.name &&
          viewBackgroundColor == other.viewBackgroundColor &&
          deepEqualsJsonValue(selectedElementIds, other.selectedElementIds) &&
          deepEqualsJsonValue(selectedGroupIds, other.selectedGroupIds));

  @override
  int get hashCode => Object.hash(
    name,
    viewBackgroundColor,
    deepHashJsonValue(selectedElementIds),
    deepHashJsonValue(selectedGroupIds),
  );
}

const Object _appStateUnset = Object();

/// Property-level delta for [ObservedAppState].
class AppStateChange {
  AppStateChange._(Map<String, Object?> deleted, Map<String, Object?> inserted)
    : deleted = deepFreezeJsonMap(deleted),
      inserted = deepFreezeJsonMap(inserted);

  /// An empty [AppStateChange] with no changes.
  factory AppStateChange.empty() =>
      AppStateChange._(const <String, Object?>{}, const <String, Object?>{});

  /// Previous property values before the change.
  final Map<String, Object?> deleted;

  /// New property values after the change.
  final Map<String, Object?> inserted;

  /// Whether no observed app-state properties changed.
  bool get isEmpty => deleted.isEmpty && inserted.isEmpty;

  /// Whether at least one observed app-state property changed.
  bool get isNotEmpty => !isEmpty;

  /// Calculates an [AppStateChange] between [prev] and [next].
  static AppStateChange calculate(
    ObservedAppState prev,
    ObservedAppState next,
  ) {
    final prevMap = prev.toMap();
    final nextMap = next.toMap();
    final del = <String, Object?>{};
    final ins = <String, Object?>{};

    for (final key in prevMap.keys) {
      if (key == 'selectedElementIds' || key == 'selectedGroupIds') {
        final pm = _asBoolMap(prevMap[key]);
        final nm = _asBoolMap(nextMap[key]);
        final dDiff = <String, bool>{};
        final iDiff = <String, bool>{};

        for (final entry in pm.entries) {
          if (!nm.containsKey(entry.key) || nm[entry.key] != entry.value) {
            dDiff[entry.key] = entry.value;
          }
        }
        for (final entry in nm.entries) {
          if (!pm.containsKey(entry.key) || pm[entry.key] != entry.value) {
            iDiff[entry.key] = entry.value;
          }
        }
        if (dDiff.isNotEmpty || iDiff.isNotEmpty) {
          del[key] = dDiff;
          ins[key] = iDiff;
        }
      } else if (prevMap[key] != nextMap[key]) {
        del[key] = prevMap[key];
        ins[key] = nextMap[key];
      }
    }

    return AppStateChange._(del, ins);
  }

  /// Returns the inverse [AppStateChange] for undo/redo.
  AppStateChange inverse() => AppStateChange._(inserted, deleted);

  /// Applies this change to [current], filtering out selection references to
  /// deleted or missing elements in [nextElements].
  ///
  /// Returns `(nextState, containsVisibleChange)`.
  (ObservedAppState, bool) applyTo(
    ObservedAppState current,
    Map<String, ExcalidrawElement> nextElements,
  ) {
    final nextSelected = LinkedHashMap<String, bool>.from(
      current.selectedElementIds,
    );
    final remSel = _asBoolMap(deleted['selectedElementIds']);
    final addSel = _asBoolMap(inserted['selectedElementIds']);
    for (final id in remSel.keys) {
      nextSelected.remove(id);
    }
    for (final entry in addSel.entries) {
      nextSelected[entry.key] = entry.value;
    }

    final nextGroups = LinkedHashMap<String, bool>.from(
      current.selectedGroupIds,
    );
    final remGroups = _asBoolMap(deleted['selectedGroupIds']);
    final addGroups = _asBoolMap(inserted['selectedGroupIds']);
    for (final id in remGroups.keys) {
      nextGroups.remove(id);
    }
    for (final entry in addGroups.entries) {
      nextGroups[entry.key] = entry.value;
    }

    // Filter out references to deleted or missing elements.
    final filteredSelected = <String, bool>{};
    var visible = false;
    if (nextSelected.isEmpty && current.selectedElementIds.isNotEmpty) {
      visible = true;
    }
    for (final entry in nextSelected.entries) {
      final element = nextElements[entry.key];
      if (element != null && !element.isDeleted) {
        filteredSelected[entry.key] = entry.value;
        if (!current.selectedElementIds.containsKey(entry.key)) {
          visible = true;
        }
      }
    }
    if (!visible &&
        !deepEqualsJsonValue(current.selectedElementIds, filteredSelected)) {
      visible = true;
    }
    if (!visible &&
        !deepEqualsJsonValue(current.selectedGroupIds, nextGroups)) {
      visible = true;
    }

    final nextState = ObservedAppState(
      name: inserted.containsKey('name')
          ? inserted['name'] as String?
          : current.name,
      viewBackgroundColor: inserted.containsKey('viewBackgroundColor')
          ? (inserted['viewBackgroundColor'] as String?) ??
                current.viewBackgroundColor
          : current.viewBackgroundColor,
      selectedElementIds: filteredSelected,
      selectedGroupIds: nextGroups,
    );

    if (nextState.name != current.name ||
        nextState.viewBackgroundColor != current.viewBackgroundColor) {
      visible = true;
    }

    return (nextState, visible);
  }

  static Map<String, bool> _asBoolMap(Object? raw) {
    if (raw is! Map) {
      return const <String, bool>{};
    }
    return <String, bool>{
      for (final entry in raw.entries)
        if (entry.value is bool) entry.key.toString(): entry.value as bool,
    };
  }
}
