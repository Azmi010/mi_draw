import '../core/model/excalidraw_element.dart';

/// Returns [elements] ordered by Excalidraw fractional `index` (stable on ties).
///
/// Fast-paths in $O(N)$ with zero allocations when [elements] are already
/// ordered or when any element lacks an `index`.
List<T> elementsInZOrder<T extends ExcalidrawElement>(List<T> elements) {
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
