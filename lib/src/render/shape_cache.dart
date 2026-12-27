import 'dart:collection';
import 'dart:ui' as ui;

import '../core/frame/frames.dart';
import '../core/geometry/bounds.dart';
import '../core/geometry/element_bounds.dart';
import '../core/geometry/spatial_index.dart';
import '../core/model/excalidraw_element.dart';
import '../core/model/linear_elements.dart';
import '../core/model/special_elements.dart';
import '../core/rough/rough_types.dart';
import 'path_conversion.dart';
import 'z_order.dart';

/// Precomputed z-order list, frame map, culling bounds, and [SpatialIndex] for
/// an immutable `scene.elements` list snapshot (`T5.02`).
class SceneRenderIndex {
  SceneRenderIndex._({
    required this.sourceElements,
    required this.sortedElements,
    required this.framesById,
    required this.cullingBounds,
    required this.spatialIndex,
  });

  /// Exact list reference this index was built from.
  final List<ExcalidrawElement> sourceElements;

  /// Elements sorted in Excalidraw z-order.
  final List<ExcalidrawElement> sortedElements;

  /// Lookup table of active/known frames keyed by frame ID.
  final Map<String, ExcalidrawFrameElement> framesById;

  /// Expanded culling bounds aligned by index with [sortedElements].
  final List<Bounds> cullingBounds;

  /// Uniform 2D grid index holding non-deleted element indices in
  /// [sortedElements].
  final SpatialIndex spatialIndex;
}

/// Cached rough drawables paired with their converted [ui.Path] lists.
class CachedDrawableEntry {
  /// Creates a [CachedDrawableEntry].
  CachedDrawableEntry({
    required List<Drawable> drawables,
    required List<List<ui.Path>> paths,
  }) : drawables = List<Drawable>.unmodifiable(drawables),
       paths = List<List<ui.Path>>.unmodifiable(paths);

  /// Cached rough drawable metadata (`shape`, `options`).
  final List<Drawable> drawables;

  /// Converted Flutter [ui.Path] lists aligned by index with [drawables].
  final List<List<ui.Path>> paths;
}

/// Bounded LRU cache for generated element paths, drawables, and bounds.
class ShapeCache {
  /// Creates a cache with at most [maxEntries] elements.
  ShapeCache({this.maxEntries = 2000}) : assert(maxEntries > 0);

  /// Shared bounded cache used by default painters.
  static final ShapeCache shared = ShapeCache();

  /// Maximum number of cached elements.
  final int maxEntries;
  final LinkedHashMap<(String, int, int), CachedDrawableEntry> _entries =
      LinkedHashMap<(String, int, int), CachedDrawableEntry>();
  final LinkedHashMap<(String, int, int), Bounds> _boundsEntries =
      LinkedHashMap<(String, int, int), Bounds>();
  SceneRenderIndex? _renderIndex;

  /// Returns a cached [SceneRenderIndex] for [elements], rebuilding only when
  /// the list identity changes or the cache is invalidated (`T5.02`).
  SceneRenderIndex renderIndexFor(List<ExcalidrawElement> elements) {
    final existing = _renderIndex;
    if (existing != null && identical(existing.sourceElements, elements)) {
      return existing;
    }

    final sorted = elementsInZOrder(elements);
    final framesById = getFramesById(sorted);
    final cullingBounds = List<Bounds>.filled(sorted.length, Bounds.zero);

    for (var i = 0; i < sorted.length; i++) {
      final element = sorted[i];
      if (element.isDeleted) continue;
      final extraTop = element is ExcalidrawFrameElement
          ? frameLabelFontSize * 3
          : 0.0;
      final padding =
          element.strokeWidth.abs() * 10 +
          element.roughness.abs() * 10 +
          extraTop;
      cullingBounds[i] = boundsFor(element).expand(padding);
    }

    final cellSize = SpatialIndex.estimateCellSize(cullingBounds);
    final spatialIndex = SpatialIndex(
      itemCount: sorted.length,
      cellSize: cellSize,
    );
    for (var i = 0; i < sorted.length; i++) {
      if (!sorted[i].isDeleted) {
        spatialIndex.insert(i, cullingBounds[i]);
      }
    }

    final built = SceneRenderIndex._(
      sourceElements: elements,
      sortedElements: sorted,
      framesById: framesById,
      cullingBounds: cullingBounds,
      spatialIndex: spatialIndex,
    );
    _renderIndex = built;
    return built;
  }

  /// Number of cached elements.
  int get length => _entries.length;

  /// Gets cached drawables and paths for [element], running [generate] only
  /// on cache miss.
  CachedDrawableEntry drawablesFor(
    ExcalidrawElement element,
    List<Drawable> Function() generate,
  ) {
    final key = (element.id, element.version, element.seed);
    final cached = _entries[key];
    if (cached != null) {
      if (_entries.length >= maxEntries) {
        _entries
          ..remove(key)
          ..[key] = cached;
      }
      return cached;
    }
    final generatedDrawables = generate();
    final paths = <List<ui.Path>>[
      for (final drawable in generatedDrawables)
        List<ui.Path>.unmodifiable(drawableToPaths(drawable)),
    ];
    final entry = CachedDrawableEntry(
      drawables: generatedDrawables,
      paths: paths,
    );
    _entries[key] = entry;
    if (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    return entry;
  }

  /// Gets paths for [element], building them on cache miss.
  List<List<ui.Path>> pathsFor(
    ExcalidrawElement element,
    List<Drawable> Function() generate,
  ) => drawablesFor(element, generate).paths;

  /// Gets one cached path for [element], building it on cache miss.
  ui.Path pathFor(ExcalidrawElement element, ui.Path Function() generate) {
    final key = (element.id, element.version, element.seed);
    final cached = _entries[key];
    if (cached != null && cached.paths.isNotEmpty) {
      if (_entries.length >= maxEntries) {
        _entries
          ..remove(key)
          ..[key] = cached;
      }
      return cached.paths.first.first;
    }
    return _storeSingle(element, generate);
  }

  /// Gets cached scene bounds for [element], computing via [getElementBounds]
  /// only on cache miss.
  Bounds boundsFor(ExcalidrawElement element) {
    if (element.angle == 0 &&
        element is! ExcalidrawLinearElement &&
        element is! ExcalidrawFreedrawElement) {
      return Bounds.fromLTWH(
        element.x,
        element.y,
        element.width,
        element.height,
      );
    }
    final key = (element.id, element.version, element.seed);
    final cached = _boundsEntries[key];
    if (cached != null) {
      return cached;
    }
    final bounds = getElementBounds(element);
    _boundsEntries[key] = bounds;
    if (_boundsEntries.length > maxEntries) {
      _boundsEntries.remove(_boundsEntries.keys.first);
    }
    return bounds;
  }

  ui.Path _storeSingle(ExcalidrawElement element, ui.Path Function() generate) {
    final key = (element.id, element.version, element.seed);
    final path = generate();
    _entries[key] = CachedDrawableEntry(
      drawables: const <Drawable>[],
      paths: <List<ui.Path>>[
        <ui.Path>[path],
      ],
    );
    if (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    return path;
  }

  /// Removes all cached entries for [elementId].
  void invalidateElement(String elementId) {
    _entries.removeWhere((key, _) => key.$1 == elementId);
    _boundsEntries.removeWhere((key, _) => key.$1 == elementId);
    _renderIndex = null;
  }

  /// Removes all cached paths, bounds, and spatial index.
  void clear() {
    _entries.clear();
    _boundsEntries.clear();
    _renderIndex = null;
  }
}
