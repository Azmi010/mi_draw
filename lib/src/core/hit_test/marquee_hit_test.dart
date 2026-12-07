import '../geometry/bounds.dart';
import '../geometry/element_bounds.dart';
import '../model/excalidraw_element.dart';
import '../model/opaque_element.dart';

/// Matching strategy for marquee box selection.
enum MarqueeSelectionMode {
  /// Selects elements whose bounding box overlaps or touches the marquee box.
  overlap,

  /// Selects elements whose bounding box is completely inside the marquee box.
  contain,
}

/// Returns all elements in [elements] matching [selectionBounds] under [mode].
///
/// Deleted elements (`isDeleted == true`) are excluded unless [includeDeleted]
/// is `true`. Non-interactive opaque elements ([ExcalidrawOpaqueElement]) are
/// always excluded.
List<ExcalidrawElement> getElementsInBounds(
  Iterable<ExcalidrawElement> elements,
  Bounds selectionBounds, {
  MarqueeSelectionMode mode = MarqueeSelectionMode.overlap,
  bool includeDeleted = false,
}) {
  final matches = <ExcalidrawElement>[];
  for (final element in elements) {
    if (!includeDeleted && element.isDeleted) {
      continue;
    }
    if (element is ExcalidrawOpaqueElement) {
      continue;
    }
    final elementBounds = getElementBounds(element);
    final isMatch = switch (mode) {
      MarqueeSelectionMode.overlap => elementBounds.intersects(selectionBounds),
      MarqueeSelectionMode.contain => _boundsContains(
        selectionBounds,
        elementBounds,
      ),
    };
    if (isMatch) {
      matches.add(element);
    }
  }
  return matches;
}

bool _boundsContains(Bounds outer, Bounds inner) =>
    inner.minX >= outer.minX &&
    inner.maxX <= outer.maxX &&
    inner.minY >= outer.minY &&
    inner.maxY <= outer.maxY;
