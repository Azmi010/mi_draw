import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('SpatialIndex', () {
    test('returns exact same visible items in z-order as brute-force scan', () {
      final rng = math.Random(1234);
      final bounds = List<Bounds>.generate(2000, (i) {
        final x = (rng.nextDouble() - 0.25) * 6000;
        final y = (rng.nextDouble() - 0.25) * 4000;
        final w = 10 + rng.nextDouble() * 180;
        final h = 10 + rng.nextDouble() * 120;
        return Bounds.fromLTWH(x, y, w, h);
      });

      final index = SpatialIndex(
        itemCount: bounds.length,
        cellSize: SpatialIndex.estimateCellSize(bounds),
      );
      for (var i = 0; i < bounds.length; i++) {
        index.insert(i, bounds[i]);
      }

      for (var frame = 0; frame < 30; frame++) {
        final region = Bounds.fromLTWH(
          -1000.0 + frame * 180,
          -500.0 + frame * 110,
          1024,
          768,
        );

        final expected = <int>[
          for (var i = 0; i < bounds.length; i++)
            if (bounds[i].intersects(region)) i,
        ];
        final candidates = index.query(region);
        // Candidates must be strictly ascending (deduplicated & z-ordered).
        for (var i = 1; i < candidates.length; i++) {
          expect(candidates[i], greaterThan(candidates[i - 1]));
        }
        final actual = <int>[
          for (final idx in candidates)
            if (bounds[idx].intersects(region)) idx,
        ];

        expect(actual, equals(expected));
      }
    });

    test('places huge elements in overflow list without losing them', () {
      final index = SpatialIndex(
        itemCount: 3,
        cellSize: 100,
        maxCellsPerItem: 16,
      );
      final huge = Bounds.fromLTWH(-5000, -5000, 10000, 10000);
      final near = Bounds.fromLTWH(10, 10, 40, 40);
      final far = Bounds.fromLTWH(2000, 2000, 40, 40);

      index
        ..insert(0, huge)
        ..insert(1, near)
        ..insert(2, far);

      expect(index.overflowCount, 1);
      final hits = index.query(Bounds.fromLTWH(0, 0, 100, 100));
      expect(hits, equals(<int>[0, 1]));
    });

    test('handles empty index and zoomed-out queries cleanly', () {
      final empty = SpatialIndex(itemCount: 0);
      expect(empty.query(Bounds.fromLTWH(0, 0, 100, 100)), isEmpty);

      final index = SpatialIndex(itemCount: 5, cellSize: 64);
      for (var i = 0; i < 5; i++) {
        index.insert(i, Bounds.fromLTWH(i * 100.0, 0, 40, 40));
      }
      final wide = index.query(Bounds.fromLTWH(-10000, -10000, 20000, 20000));
      expect(wide, equals(<int>[0, 1, 2, 3, 4]));
    });

    test(
      'ShapeCache caches and invalidates SceneRenderIndex by list identity',
      () {
        final cache = ShapeCache();
        final elements = <ExcalidrawElement>[
          ExcalidrawRectangleElement(
            id: 'r1',
            x: 0,
            y: 0,
            width: 50,
            height: 50,
          ),
          ExcalidrawRectangleElement(
            id: 'r2',
            x: 2000,
            y: 2000,
            width: 50,
            height: 50,
          ),
        ];

        final first = cache.renderIndexFor(elements);
        final second = cache.renderIndexFor(elements);
        expect(identical(first, second), isTrue);

        cache.invalidateElement('r1');
        final afterInvalidate = cache.renderIndexFor(elements);
        expect(identical(first, afterInvalidate), isFalse);

        final updated = <ExcalidrawElement>[...elements];
        final afterNewList = cache.renderIndexFor(updated);
        expect(identical(afterInvalidate, afterNewList), isFalse);
      },
    );
  });
}
