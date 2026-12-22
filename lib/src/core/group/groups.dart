import '../model/excalidraw_element.dart';
import '../model/opaque_element.dart';

/// Pure-Dart helpers for Excalidraw-compatible element grouping and nested
/// group selection.
///
/// In Excalidraw, each element's [ExcalidrawElement.groupIds] list is ordered
/// from **innermost** group (index `0`) to **outermost** group (last index).
/// When editing a nested group (`editingGroupId != null`), selection and
/// grouping operations operate one level inside that group.

/// Returns `true` if [element] belongs to [groupId].
bool isElementInGroup(ExcalidrawElement element, String groupId) =>
    element.groupIds.contains(groupId);

/// Returns all active (non-deleted) elements in [elements] that belong to
/// [groupId], preserving z-order.
///
/// Non-interactive [ExcalidrawOpaqueElement]s are excluded unless
/// [includeOpaque] is `true`.
List<ExcalidrawElement> getElementsInGroup(
  Iterable<ExcalidrawElement> elements,
  String groupId, {
  bool includeDeleted = false,
  bool includeOpaque = false,
}) => <ExcalidrawElement>[
  for (final element in elements)
    if ((includeDeleted || !element.isDeleted) &&
        (includeOpaque || element is! ExcalidrawOpaqueElement) &&
        element.groupIds.contains(groupId))
      element,
];

/// Returns the outermost group ID of [element] strictly inside
/// [editingGroupId], or `null` if [element] has no selectable group at that
/// level.
///
/// - When [editingGroupId] is `null`, returns `element.groupIds.last` (or
///   `null` if ungrouped).
/// - When [editingGroupId] is non-null, finds its index in
///   `element.groupIds` and returns the group immediately inside it
///   (`index - 1`), or `null` if [element] is not in [editingGroupId] or is a
///   direct leaf child of it.
String? getSelectedGroupIdOfElement(
  ExcalidrawElement element, {
  String? editingGroupId,
}) {
  final groupIds = element.groupIds;
  if (groupIds.isEmpty) {
    return null;
  }
  if (editingGroupId == null) {
    return groupIds.last;
  }
  final idx = groupIds.indexOf(editingGroupId);
  if (idx <= 0) {
    return null;
  }
  return groupIds[idx - 1];
}

/// Returns the effective group IDs of [element] outside [editingGroupId]
/// (inclusive of the outermost group inside [editingGroupId]).
///
/// Returns an empty list if [element] is not inside [editingGroupId] (when
/// [editingGroupId] is non-null) or has no group at the current level.
List<String> getSelectableGroupIdsForElement(
  ExcalidrawElement element, {
  String? editingGroupId,
}) {
  final groupIds = element.groupIds;
  if (groupIds.isEmpty) {
    return const <String>[];
  }
  if (editingGroupId == null) {
    return List<String>.unmodifiable(groupIds);
  }
  final idx = groupIds.indexOf(editingGroupId);
  if (idx <= 0) {
    return const <String>[];
  }
  return List<String>.unmodifiable(groupIds.sublist(0, idx));
}

/// Expands [selectedIds] to include all active sibling elements that share the
/// same selectable group (respecting [editingGroupId]).
///
/// Elements that are not in any group at the current level remain selected
/// individually.
Set<String> expandSelectionWithGroups(
  Iterable<ExcalidrawElement> elements,
  Iterable<String> selectedIds, {
  String? editingGroupId,
}) {
  final activeElements = <ExcalidrawElement>[
    for (final element in elements)
      if (!element.isDeleted && element is! ExcalidrawOpaqueElement) element,
  ];
  final byId = <String, ExcalidrawElement>{
    for (final element in activeElements) element.id: element,
  };

  final result = <String>{};
  final targetGroups = <String>{};

  for (final id in selectedIds) {
    final element = byId[id];
    if (element == null) {
      continue;
    }
    result.add(id);
    final groupId = getSelectedGroupIdOfElement(
      element,
      editingGroupId: editingGroupId,
    );
    if (groupId != null) {
      targetGroups.add(groupId);
    }
  }

  if (targetGroups.isEmpty) {
    return result;
  }

  for (final element in activeElements) {
    final groupId = getSelectedGroupIdOfElement(
      element,
      editingGroupId: editingGroupId,
    );
    if (groupId != null && targetGroups.contains(groupId)) {
      result.add(element.id);
    }
  }

  return result;
}

/// Computes the set of group IDs currently selected given [selectedIds] and
/// [editingGroupId].
///
/// A group is considered selected when at least one active element whose
/// outermost selectable group is that `groupId` is in [selectedIds], and all
/// active members of that group are selected.
Set<String> computeSelectedGroupIds(
  Iterable<ExcalidrawElement> elements,
  Set<String> selectedIds, {
  String? editingGroupId,
}) {
  if (selectedIds.isEmpty) {
    return const <String>{};
  }
  final groupMembers = <String, Set<String>>{};
  for (final element in elements) {
    if (element.isDeleted || element is ExcalidrawOpaqueElement) {
      continue;
    }
    final groupId = getSelectedGroupIdOfElement(
      element,
      editingGroupId: editingGroupId,
    );
    if (groupId == null) {
      continue;
    }
    (groupMembers[groupId] ??= <String>{}).add(element.id);
  }

  final selectedGroups = <String>{};
  for (final entry in groupMembers.entries) {
    if (entry.value.isNotEmpty && entry.value.every(selectedIds.contains)) {
      selectedGroups.add(entry.key);
    }
  }
  return selectedGroups;
}

/// Returns `true` if [selectedElements] can be grouped into a new group at the
/// current [editingGroupId] level.
///
/// Requires at least 2 active non-opaque elements that do not all already share
/// the exact same outermost selectable group.
bool canGroupElements(
  Iterable<ExcalidrawElement> selectedElements, {
  String? editingGroupId,
}) {
  final eligible = <ExcalidrawElement>[
    for (final element in selectedElements)
      if (!element.isDeleted && element is! ExcalidrawOpaqueElement) element,
  ];
  if (eligible.length < 2) {
    return false;
  }
  final topGroups = <String?>{
    for (final element in eligible)
      getSelectedGroupIdOfElement(element, editingGroupId: editingGroupId),
  };
  if (topGroups.length == 1 && topGroups.first != null) {
    return false;
  }
  return true;
}

/// Returns `true` if at least one element in [selectedElements] belongs to a
/// group that can be ungrouped at the current [editingGroupId] level.
bool canUngroupElements(
  Iterable<ExcalidrawElement> selectedElements, {
  String? editingGroupId,
}) {
  for (final element in selectedElements) {
    if (element.isDeleted || element is ExcalidrawOpaqueElement) {
      continue;
    }
    if (getSelectedGroupIdOfElement(element, editingGroupId: editingGroupId) !=
        null) {
      return true;
    }
  }
  return false;
}

/// Returns the updated `groupIds` list for [element] when adding it to
/// [newGroupId] while optionally editing [editingGroupId].
///
/// If [editingGroupId] is present in [element.groupIds], [newGroupId] is
/// inserted immediately before [editingGroupId] so the new subgroup remains
/// nested inside [editingGroupId]. Otherwise [newGroupId] is appended as the
/// outermost group.
List<String> addElementToGroupIds(
  List<String> currentGroupIds,
  String newGroupId, {
  String? editingGroupId,
}) {
  if (currentGroupIds.contains(newGroupId)) {
    return currentGroupIds;
  }
  if (editingGroupId != null) {
    final idx = currentGroupIds.indexOf(editingGroupId);
    if (idx != -1) {
      return <String>[
        ...currentGroupIds.sublist(0, idx),
        newGroupId,
        ...currentGroupIds.sublist(idx),
      ];
    }
  }
  return <String>[...currentGroupIds, newGroupId];
}

/// Returns the updated `groupIds` list for [element] after removing
/// [groupIdsToRemove].
List<String> removeGroupIds(
  List<String> currentGroupIds,
  Set<String> groupIdsToRemove,
) {
  if (currentGroupIds.isEmpty || groupIdsToRemove.isEmpty) {
    return currentGroupIds;
  }
  final next = <String>[
    for (final gid in currentGroupIds)
      if (!groupIdsToRemove.contains(gid)) gid,
  ];
  return next.length == currentGroupIds.length ? currentGroupIds : next;
}

/// Computes the set of outermost group IDs (strictly inside [editingGroupId])
/// belonging to the elements matching [targetIds].
Set<String> getTopLevelGroupIdsToUngroup(
  Iterable<ExcalidrawElement> elements,
  Set<String> targetIds, {
  String? editingGroupId,
}) {
  final groupsToRemove = <String>{};
  for (final element in elements) {
    if (element.isDeleted || !targetIds.contains(element.id)) {
      continue;
    }
    final groupId = getSelectedGroupIdOfElement(
      element,
      editingGroupId: editingGroupId,
    );
    if (groupId != null) {
      groupsToRemove.add(groupId);
    }
  }
  return groupsToRemove;
}

/// Remaps `groupIds` on duplicated or pasted elements so cloned groups receive
/// fresh, independent group IDs.
///
/// [generateGroupId] is called once per distinct original group ID encountered
/// in [copies].
List<T> remapGroupIdsForDuplication<T extends ExcalidrawElement>(
  List<T> copies, {
  required String Function() generateGroupId,
}) {
  final groupIdMap = <String, String>{};
  return <T>[
    for (final element in copies)
      if (element.groupIds.isEmpty)
        element
      else
        element.copyWithGroupIds(<String>[
          for (final oldGid in element.groupIds)
            groupIdMap.putIfAbsent(oldGid, generateGroupId),
        ]) as T,
  ];
}

/// Returns `true` if [elements] still contains at least one active element in
/// [groupId].
bool groupExistsInElements(
  Iterable<ExcalidrawElement> elements,
  String groupId,
) => elements.any(
  (element) => !element.isDeleted && element.groupIds.contains(groupId),
);
