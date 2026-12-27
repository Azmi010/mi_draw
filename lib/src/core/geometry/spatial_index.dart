import 'dart:math' as math;
import 'dart:typed_data';

import 'bounds.dart';

/// Pure-Dart uniform 2D grid spatial index for fast viewport culling and
/// region queries while preserving ascending item index order (z-order).
///
/// Items whose expanded bounding box spans more than [maxCellsPerItem] cells
/// are stored in an overflow list so huge elements (such as full-canvas frames
/// or long diagonal lines) do not bloat the grid.
class SpatialIndex {
  /// Creates a [SpatialIndex] for [itemCount] indexed items.
  SpatialIndex({
    required int itemCount,
    this.cellSize = 256.0,
    this.maxCellsPerItem = 64,
  }) : assert(itemCount >= 0),
       assert(cellSize > 0),
       assert(maxCellsPerItem > 0),
       _itemCount = itemCount,
       _queryStamps = Int32List(itemCount);

  /// Width and height of each uniform grid cell in scene coordinates.
  final double cellSize;

  /// Maximum number of grid cells a single item may be inserted into before
  /// being placed in the overflow list.
  final int maxCellsPerItem;

  final int _itemCount;
  final Map<int, List<int>> _cells = <int, List<int>>{};
  final List<int> _overflow = <int>[];
  final Int32List _queryStamps;
  int _stamp = 0;

  /// Total number of grid cells currently populated.
  int get cellCount => _cells.length;

  /// Number of items placed in the overflow list.
  int get overflowCount => _overflow.length;

  /// Inserts [index] (must be in `[0, itemCount)`) with its world-space
  /// [bounds] into the grid.
  void insert(int index, Bounds bounds) {
    if (!bounds.minX.isFinite ||
        !bounds.minY.isFinite ||
        !bounds.maxX.isFinite ||
        !bounds.maxY.isFinite) {
      _overflow.add(index);
      return;
    }

    final minCellX = _cellCoord(bounds.minX);
    final maxCellX = _cellCoord(bounds.maxX);
    final minCellY = _cellCoord(bounds.minY);
    final maxCellY = _cellCoord(bounds.maxY);

    final spanX = maxCellX - minCellX + 1;
    final spanY = maxCellY - minCellY + 1;
    if (spanX <= 0 || spanY <= 0 || spanX * spanY > maxCellsPerItem) {
      _overflow.add(index);
      return;
    }

    for (var cy = minCellY; cy <= maxCellY; cy++) {
      for (var cx = minCellX; cx <= maxCellX; cx++) {
        final key = _cellKey(cx, cy);
        final bucket = _cells[key];
        if (bucket == null) {
          _cells[key] = <int>[index];
        } else {
          bucket.add(index);
        }
      }
    }
  }

  /// Returns all candidate item indices whose grid cells intersect [region],
  /// deduplicated and sorted in ascending order (preserving z-order).
  ///
  /// Callers should still perform an exact `bounds.intersects(region)` check
  /// on each returned index to reject cell-level false positives.
  List<int> query(Bounds region) {
    if (_itemCount == 0 ||
        !region.minX.isFinite ||
        !region.minY.isFinite ||
        !region.maxX.isFinite ||
        !region.maxY.isFinite) {
      return const <int>[];
    }

    _stamp++;
    if (_stamp >= 0x7FFFFFFF) {
      _queryStamps.fillRange(0, _queryStamps.length, 0);
      _stamp = 1;
    }
    final currentStamp = _stamp;

    final result = <int>[];
    for (var i = 0; i < _overflow.length; i++) {
      final idx = _overflow[i];
      if (_queryStamps[idx] != currentStamp) {
        _queryStamps[idx] = currentStamp;
        result.add(idx);
      }
    }

    final minCellX = _cellCoord(region.minX);
    final maxCellX = _cellCoord(region.maxX);
    final minCellY = _cellCoord(region.minY);
    final maxCellY = _cellCoord(region.maxY);

    // If the viewport is zoomed far out, scanning all items directly is faster
    // than hashing thousands of empty grid cells.
    final spanX = maxCellX - minCellX + 1;
    final spanY = maxCellY - minCellY + 1;
    if (spanX > 64 || spanY > 64 || spanX * spanY > _cells.length * 2 + 16) {
      for (var i = 0; i < _itemCount; i++) {
        result.add(i);
      }
      return result.length == _itemCount
          ? result
          : (result..sort());
    }

    for (var cy = minCellY; cy <= maxCellY; cy++) {
      for (var cx = minCellX; cx <= maxCellX; cx++) {
        final bucket = _cells[_cellKey(cx, cy)];
        if (bucket == null) continue;
        for (var i = 0; i < bucket.length; i++) {
          final idx = bucket[i];
          if (_queryStamps[idx] != currentStamp) {
            _queryStamps[idx] = currentStamp;
            result.add(idx);
          }
        }
      }
    }

    if (result.length > 1) {
      result.sort();
    }
    return result;
  }

  int _cellCoord(double value) => (value / cellSize).floor();

  // Packs two signed 26-bit cell coordinates into one SMI-safe integer key.
  int _cellKey(int cx, int cy) {
    final x = cx & 0x3FFFFFF;
    final y = cy & 0x3FFFFFF;
    return (x << 26) | y;
  }

  /// Computes a balanced cell size for a scene of [elementBounds].
  static double estimateCellSize(List<Bounds> elementBounds) {
    if (elementBounds.isEmpty) return 256;
    var sum = 0.0;
    var count = 0;
    final step = math.max(1, elementBounds.length ~/ 128);
    for (var i = 0; i < elementBounds.length; i += step) {
      final b = elementBounds[i];
      final maxSide = math.max(b.width, b.height);
      if (maxSide.isFinite && maxSide > 0) {
        sum += maxSide;
        count++;
      }
    }
    if (count == 0) return 256;
    final avg = sum / count;
    return (avg * 2.5).clamp(128.0, 1024.0);
  }
}
