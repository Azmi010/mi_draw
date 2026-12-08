import 'dart:collection';
import 'dart:ui' as ui;

import '../core/model/excalidraw_element.dart';
import '../core/rough/rough_types.dart';
import 'path_conversion.dart';

/// Bounded LRU cache for generated element paths.
class ShapeCache {
  /// Creates a cache with at most [maxEntries] elements.
  ShapeCache({this.maxEntries = 2000}) : assert(maxEntries > 0);

  /// Shared bounded cache used by default painters.
  static final ShapeCache shared = ShapeCache();

  /// Maximum number of cached elements.
  final int maxEntries;
  final LinkedHashMap<(String, int, int), List<List<ui.Path>>> _entries =
      LinkedHashMap<(String, int, int), List<List<ui.Path>>>();

  /// Number of cached elements.
  int get length => _entries.length;

  /// Gets paths for [element], building them on cache miss.
  List<List<ui.Path>> pathsFor(
    ExcalidrawElement element,
    List<Drawable> Function() generate,
  ) {
    final key = (element.id, element.version, element.seed);
    final cached = _entries.remove(key);
    if (cached != null) {
      _entries[key] = cached;
      return cached;
    }
    final paths = List<List<ui.Path>>.unmodifiable(
      generate().map(
        (drawable) => List<ui.Path>.unmodifiable(drawableToPaths(drawable)),
      ),
    );
    _entries[key] = paths;
    if (_entries.length > maxEntries) _entries.remove(_entries.keys.first);
    return paths;
  }

  /// Gets one cached path for [element], building it on cache miss.
  ui.Path pathFor(ExcalidrawElement element, ui.Path Function() generate) {
    final key = (element.id, element.version, element.seed);
    final cached = _entries.remove(key);
    if (cached != null && cached.isNotEmpty) {
      _entries[key] = cached;
      return cached.first.first;
    }
    return _storeSingle(element, generate);
  }

  ui.Path _storeSingle(ExcalidrawElement element, ui.Path Function() generate) {
    final key = (element.id, element.version, element.seed);
    final path = generate();
    _entries[key] = <List<ui.Path>>[
      <ui.Path>[path],
    ];
    if (_entries.length > maxEntries) _entries.remove(_entries.keys.first);
    return path;
  }

  /// Removes all cached entries for [elementId].
  void invalidateElement(String elementId) {
    _entries.removeWhere((key, _) => key.$1 == elementId);
  }

  /// Removes all cached paths.
  void clear() => _entries.clear();
}
