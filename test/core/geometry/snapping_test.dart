import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

ExcalidrawRectangleElement _rect(
  String id,
  double x,
  double y,
  double width,
  double height, {
  bool isDeleted = false,
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: width,
  height: height,
  isDeleted: isDeleted,
);

void main() {
  group('snapDistanceForZoom', () {
    test('scales default threshold inversely with zoom', () {
      expect(snapDistanceForZoom(1), defaultSnapDistancePx);
      expect(snapDistanceForZoom(2), defaultSnapDistancePx / 2);
      expect(snapDistanceForZoom(0.5), defaultSnapDistancePx * 2);
    });

    test('falls back to zoom 1.0 for invalid zoom values', () {
      expect(snapDistanceForZoom(0), defaultSnapDistancePx);
      expect(snapDistanceForZoom(-2), defaultSnapDistancePx);
      expect(snapDistanceForZoom(double.nan), defaultSnapDistancePx);
      expect(snapDistanceForZoom(double.infinity), defaultSnapDistancePx);
    });
  });

  group('snapToObjects - point snapping', () {
    test('returns none when snapDistance <= 0 or no references', () {
      final resultZero = snapToObjects(
        selectionBounds: const Bounds(10, 10, 110, 60),
        referenceElements: <ExcalidrawElement>[_rect('a', 12, 12, 100, 50)],
        snapDistance: 0,
      );
      expect(resultZero.hasSnap, isFalse);

      final resultEmpty = snapToObjects(
        selectionBounds: const Bounds(10, 10, 110, 60),
        referenceElements: const <ExcalidrawElement>[],
        snapDistance: 8,
      );
      expect(resultEmpty.hasSnap, isFalse);
    });

    test('snaps left edges vertically and emits PointSnapGuide', () {
      final ref = _rect('ref', 100, 0, 80, 50);
      final result = snapToObjects(
        selectionBounds: const Bounds(105, 120, 185, 170),
        referenceElements: <ExcalidrawElement>[ref],
        snapDistance: 8,
      );

      expect(result.hasSnap, isTrue);
      expect(result.offsetX, closeTo(-5, 1e-6));
      expect(result.offsetY, 0);
      expect(result.guides, hasLength(1));

      final guide = result.guides.single as PointSnapGuide;
      expect(guide.orientation, SnapOrientation.vertical);
      expect(guide.value, closeTo(100, 1e-6));
      expect(guide.start, closeTo(0, 1e-6));
      expect(guide.end, closeTo(170, 1e-6));
      expect(guide.points, isNotEmpty);
    });

    test('snaps horizontal centers independently of vertical axis', () {
      final ref = _rect('ref', 0, 100, 100, 60); // center (50, 130)
      final result = snapToObjects(
        selectionBounds: const Bounds(204, 114, 304, 154), // center (254, 134)
        referenceElements: <ExcalidrawElement>[ref],
        snapDistance: 8,
      );

      expect(result.hasSnap, isTrue);
      expect(result.offsetX, 0);
      expect(result.offsetY, closeTo(-4, 1e-6));

      final guide = result.guides.single as PointSnapGuide;
      expect(guide.orientation, SnapOrientation.horizontal);
      expect(guide.value, closeTo(130, 1e-6));
    });

    test('snaps both X and Y simultaneously', () {
      final refX = _rect('refX', 200, 0, 60, 40);
      final refY = _rect('refY', 0, 150, 60, 40);
      final result = snapToObjects(
        selectionBounds: const Bounds(203, 154, 263, 194),
        referenceElements: <ExcalidrawElement>[refX, refY],
        snapDistance: 8,
      );

      expect(result.offsetX, closeTo(-3, 1e-6));
      expect(result.offsetY, closeTo(-4, 1e-6));
      expect(result.guides, hasLength(2));
    });

    test('chooses closest reference anchor when multiple are in range', () {
      final far = _rect('far', 107, 0, 50, 50);
      final near = _rect('near', 102, 0, 50, 50);
      final result = snapToObjects(
        selectionBounds: const Bounds(100, 100, 150, 150),
        referenceElements: <ExcalidrawElement>[far, near],
        snapDistance: 8,
      );

      expect(result.offsetX, closeTo(2, 1e-6));
    });

    test('includes multiple tied reference elements in one guide', () {
      final r1 = _rect('r1', 100, 0, 50, 40);
      final r2 = _rect('r2', 100, 200, 50, 40);
      final result = snapToObjects(
        selectionBounds: const Bounds(103, 80, 153, 120),
        referenceElements: <ExcalidrawElement>[r1, r2],
        snapDistance: 8,
      );

      final guide = result.guides.single as PointSnapGuide;
      expect(guide.start, closeTo(0, 1e-6));
      expect(guide.end, closeTo(240, 1e-6));
    });

    test('ignores deleted and zero-size reference elements', () {
      final deleted = _rect('d', 100, 100, 50, 50, isDeleted: true);
      final zero = _rect('z', 100, 100, 0, 0);
      final result = snapToObjects(
        selectionBounds: const Bounds(102, 102, 152, 152),
        referenceElements: <ExcalidrawElement>[deleted, zero],
        snapDistance: 8,
      );

      expect(result.hasSnap, isFalse);
    });

    test('does not snap when outside threshold', () {
      final ref = _rect('ref', 100, 0, 80, 50);
      final result = snapToObjects(
        selectionBounds: const Bounds(110, 120, 190, 170),
        referenceElements: <ExcalidrawElement>[ref],
        snapDistance: 8,
      );

      expect(result.hasSnap, isFalse);
      expect(result.offsetX, 0);
      expect(result.offsetY, 0);
    });
  });

  group('snapToObjects - gap snapping', () {
    test('snaps horizontally to match equal gap to the right', () {
      // A: [0..50], B: [80..130] (gap = 30). Target right: 160..210.
      final a = _rect('a', 0, 0, 50, 40);
      final b = _rect('b', 80, 0, 50, 40);
      final result = snapToObjects(
        selectionBounds: const Bounds(163, 0, 213, 40),
        referenceElements: <ExcalidrawElement>[a, b],
        snapDistance: 8,
      );

      expect(result.offsetX, closeTo(-3, 1e-6));
      final gapGuides = result.guides.whereType<GapSnapGuide>().toList();
      expect(gapGuides, hasLength(2));
      expect(gapGuides[0].distance, closeTo(30, 1e-6));
      expect(gapGuides[1].distance, closeTo(30, 1e-6));
    });

    test('snaps horizontally to center between two elements', () {
      // A: [0..50], B: [200..250] (gap = 150). Drag width 50 -> centered at 100..150.
      final a = _rect('a', 0, 0, 50, 40);
      final b = _rect('b', 200, 0, 50, 40);
      final result = snapToObjects(
        selectionBounds: const Bounds(104, 0, 154, 40),
        referenceElements: <ExcalidrawElement>[a, b],
        snapDistance: 8,
      );

      expect(result.offsetX, closeTo(-4, 1e-6));
      final gapGuides = result.guides.whereType<GapSnapGuide>().toList();
      expect(gapGuides, hasLength(2));
      expect(gapGuides[0].distance, closeTo(50, 1e-6));
      expect(gapGuides[1].distance, closeTo(50, 1e-6));
    });

    test('snaps vertically to match equal gap below', () {
      // A: y=[0..40], B: y=[70..110] (gap = 30). Target bottom: y=[140..180].
      final a = _rect('a', 0, 0, 50, 40);
      final b = _rect('b', 0, 70, 50, 40);
      final result = snapToObjects(
        selectionBounds: const Bounds(0, 136, 50, 176),
        referenceElements: <ExcalidrawElement>[a, b],
        snapDistance: 8,
      );

      expect(result.offsetY, closeTo(4, 1e-6));
      final gapGuides = result.guides.whereType<GapSnapGuide>().toList();
      expect(gapGuides, hasLength(2));
      expect(gapGuides[0].orientation, SnapOrientation.vertical);
      expect(gapGuides[0].distance, closeTo(30, 1e-6));
      expect(gapGuides[1].distance, closeTo(30, 1e-6));
    });
  });

  group('grid snapping', () {
    test('snapToGridValue rounds to nearest multiple including negatives', () {
      expect(snapToGridValue(0, 20), 0);
      expect(snapToGridValue(9.9, 20), 0);
      expect(snapToGridValue(10, 20), 20);
      expect(snapToGridValue(33, 20), 40);
      expect(snapToGridValue(-9, 20), 0);
      expect(snapToGridValue(-11, 20), -20);
    });

    test('snapToGridValue returns unchanged value when gridSize <= 0', () {
      expect(snapToGridValue(13.5, 0), 13.5);
      expect(snapToGridValue(13.5, -10), 13.5);
      expect(snapToGridValue(double.nan, 20), isNaN);
    });

    test('snapPointToGrid snaps both axes', () {
      final snapped = snapPointToGrid(const Point2D(27, 52), 20);
      expect(snapped.x, 20);
      expect(snapped.y, 60);
      expect(snapPointToGrid(const Point2D(27, 52), 0), const Point2D(27, 52));
    });

    test('getGridSnapOffset snaps top-left corner of bounds', () {
      final offset = getGridSnapOffset(const Bounds(27, 52, 107, 112), 20);
      expect(offset.x, closeTo(-7, 1e-6));
      expect(offset.y, closeTo(8, 1e-6));
      expect(
        getGridSnapOffset(const Bounds(27, 52, 107, 112), 0),
        const Point2D(0, 0),
      );
    });
  });
}
