import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

void main() {
  group('hitTestBasicShape helpers', () {
    test('hasElementFill distinguishes transparent and colored fills', () {
      final transparent = ExcalidrawRectangleElement(id: 'r1');
      final empty = ExcalidrawRectangleElement(id: 'r2', backgroundColor: '');
      final filled = ExcalidrawRectangleElement(
        id: 'r3',
        backgroundColor: '#ff0000',
      );

      expect(hasElementFill(transparent), isFalse);
      expect(hasElementFill(empty), isFalse);
      expect(hasElementFill(filled), isTrue);
    });

    test(
      'getShapeHitTestTolerance scales threshold by zoom and strokeWidth',
      () {
        final rect = ExcalidrawRectangleElement(id: 'r1', strokeWidth: 4);

        expect(getShapeHitTestTolerance(rect, threshold: 10), 12.0);
        expect(getShapeHitTestTolerance(rect, threshold: 10, zoom: 2), 7.0);
        expect(getShapeHitTestTolerance(rect, threshold: 10, zoom: 0.5), 22.0);
        expect(getShapeHitTestTolerance(rect, threshold: -5), 2.0);
      },
    );
  });

  group('Rectangle hit-testing', () {
    test('hits stroke within touch tolerance and misses outside', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 200,
        height: 100,
        strokeWidth: 2, // half = 1
      );

      // On top edge: distance = 0
      expect(distanceToBasicShape(rect, const Point2D(200, 100)), 0.0);
      expect(
        hitTestBasicShape(rect, const Point2D(200, 100), threshold: 10),
        isTrue,
      );

      // 11 px outside top edge: <= 10 + 1 = 11 -> hit
      expect(distanceToBasicShape(rect, const Point2D(200, 89)), 11.0);
      expect(
        hitTestBasicShape(rect, const Point2D(200, 89), threshold: 10),
        isTrue,
      );

      // 11.5 px outside top edge: > 11 -> miss
      expect(
        hitTestBasicShape(rect, const Point2D(200, 88.5), threshold: 10),
        isFalse,
      );

      // With zoom = 2.0, tolerance = 10/2 + 1 = 6 -> 7 px away misses
      expect(
        hitTestBasicShape(rect, const Point2D(200, 93), threshold: 10, zoom: 2),
        isFalse,
      );
      expect(
        hitTestBasicShape(rect, const Point2D(200, 94), threshold: 10, zoom: 2),
        isTrue,
      );
    });

    test('transparent rectangle does not hit hollow interior, filled does', () {
      final hollow = ExcalidrawRectangleElement(
        id: 'r-hollow',
        x: 0,
        y: 0,
        width: 200,
        height: 200,
        strokeWidth: 2,
      );
      final filled = hollow.copyWith(
        id: 'r-filled',
        backgroundColor: '#a5d8ff',
      );
      const center = Point2D(100, 100);

      expect(isPointInBasicShapeFill(hollow, center), isTrue);
      expect(hitTestBasicShape(hollow, center, threshold: 10), isFalse);
      expect(
        hitTestBasicShape(
          hollow,
          center,
          threshold: 10,
          treatTransparentAsFilled: true,
        ),
        isTrue,
      );

      expect(hitTestBasicShape(filled, center, threshold: 10), isTrue);
      expect(
        hitTestBasicShape(filled, center, threshold: 10, includeFill: false),
        isFalse,
      );
    });

    test('rounded rectangle excludes cut-off corner region', () {
      final rounded = ExcalidrawRectangleElement(
        id: 'r-round',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        strokeWidth: 2,
        backgroundColor: '#ffec99',
        roundness: Roundness(type: 3, value: 32), // r = 25 (<= 128)
      );

      // Sharp corner (0, 0) is outside the rounded corner arc:
      // distance from (25, 25) to (0, 0) is 25*sqrt(2) ≈ 35.355, minus r=25 => ~10.355
      final cornerDist = distanceToBasicShape(rounded, const Point2D(0, 0));
      expect(cornerDist, closeTo(25 * math.sqrt2 - 25, 1e-6));
      expect(isPointInBasicShapeFill(rounded, const Point2D(0, 0)), isFalse);
      expect(
        hitTestBasicShape(rounded, const Point2D(0, 0), threshold: 5),
        isFalse,
      );

      // Point on the rounded corner arc: (25 - 25/sqrt(2), 25 - 25/sqrt(2))
      const arcOffset = 25.0 - 25.0 / math.sqrt2;
      const onArc = Point2D(arcOffset, arcOffset);
      expect(distanceToBasicShape(rounded, onArc), closeTo(0.0, 1e-6));
      expect(hitTestBasicShape(rounded, onArc, threshold: 0), isTrue);
    });

    test('rotated rectangle transforms point into local space', () {
      final rotated = ExcalidrawRectangleElement(
        id: 'r-rot',
        x: 0,
        y: 0,
        width: 100,
        height: 40,
        angle: math.pi / 2, // 90 deg around center (50, 20)
        strokeWidth: 2,
        backgroundColor: '#b2f2bb',
      );

      // After 90 deg rotation around (50, 20), box spans x:[30,70], y:[-30,70].
      expect(hitTestBasicShape(rotated, const Point2D(50, 60)), isTrue);
      expect(hitTestBasicShape(rotated, const Point2D(50, -20)), isTrue);
      // Original unrotated right edge (95, 20) is now outside!
      expect(
        hitTestBasicShape(rotated, const Point2D(95, 20), threshold: 5),
        isFalse,
      );
    });
  });

  group('Ellipse hit-testing', () {
    test('circle and non-uniform ellipse stroke and fill', () {
      final ellipse = ExcalidrawEllipseElement(
        id: 'e1',
        x: 0,
        y: 0,
        width: 200, // rx = 100
        height: 100, // ry = 50
        strokeWidth: 2,
      );

      // Center (100, 50) is inside fill, 50 px from nearest perimeter point
      expect(
        distanceToBasicShape(ellipse, const Point2D(100, 50)),
        closeTo(50.0, 1e-6),
      );
      expect(isPointInBasicShapeFill(ellipse, const Point2D(100, 50)), isTrue);
      expect(hitTestBasicShape(ellipse, const Point2D(100, 50)), isFalse);

      // Filled ellipse hits center
      final filled = ellipse.copyWith(backgroundColor: '#ffc9c9');
      expect(hitTestBasicShape(filled, const Point2D(100, 50)), isTrue);

      // Right vertex (200, 50) is on perimeter
      expect(
        distanceToBasicShape(ellipse, const Point2D(200, 50)),
        closeTo(0.0, 1e-6),
      );
      expect(
        hitTestBasicShape(ellipse, const Point2D(200, 50), threshold: 0),
        isTrue,
      );

      // Bounding box corner (0, 0) is outside ellipse
      expect(isPointInBasicShapeFill(ellipse, const Point2D(0, 0)), isFalse);
      expect(
        hitTestBasicShape(filled, const Point2D(0, 0), threshold: 5),
        isFalse,
      );

      // Point near evolute cusp on major axis: local (20, 0) -> scene (120, 50)
      final dCusp = distanceToBasicShape(ellipse, const Point2D(120, 50));
      expect(dCusp, greaterThan(0));
      expect(dCusp, lessThan(50));
    });

    test('tall ellipse (ry > rx) and rotated ellipse', () {
      final tall = ExcalidrawEllipseElement(
        id: 'e-tall',
        x: 0,
        y: 0,
        width: 60, // rx = 30
        height: 160, // ry = 80
        angle: math.pi / 4,
        strokeWidth: 2,
        backgroundColor: '#d0bfff',
      );

      // Center is invariant under rotation
      expect(hitTestBasicShape(tall, const Point2D(30, 80)), isTrue);

      // Top vertex (30, 0) rotated by 45 deg around (30, 80)
      final rotatedTop = pointRotateRadians(
        const Point2D(30, 0),
        const Point2D(30, 80),
        math.pi / 4,
      );
      expect(distanceToBasicShape(tall, rotatedTop), closeTo(0.0, 1e-6));
      expect(hitTestBasicShape(tall, rotatedTop, threshold: 0), isTrue);
    });
  });

  group('Diamond hit-testing', () {
    test('unrounded diamond stroke, fill, and bounding corner exclusion', () {
      final diamond = ExcalidrawDiamondElement(
        id: 'd1',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        strokeWidth: 2,
      );

      // Center (50, 50): distance to edge is 50 / sqrt(2) ≈ 35.355
      expect(
        distanceToBasicShape(diamond, const Point2D(50, 50)),
        closeTo(50 / math.sqrt2, 1e-6),
      );
      expect(hitTestBasicShape(diamond, const Point2D(50, 50)), isFalse);

      final filled = diamond.copyWith(backgroundColor: '#99e9f2');
      expect(hitTestBasicShape(filled, const Point2D(50, 50)), isTrue);

      // Midpoint of top-right edge (75, 25) is on perimeter
      expect(
        distanceToBasicShape(diamond, const Point2D(75, 25)),
        closeTo(0.0, 1e-6),
      );
      expect(
        hitTestBasicShape(diamond, const Point2D(75, 25), threshold: 0),
        isTrue,
      );

      // Bounding-box corner (5, 5) is well outside diamond
      expect(isPointInBasicShapeFill(filled, const Point2D(5, 5)), isFalse);
      expect(
        hitTestBasicShape(filled, const Point2D(5, 5), threshold: 5),
        isFalse,
      );
    });

    test('rounded diamond excludes sharp tip outside corner curve', () {
      final rounded = ExcalidrawDiamondElement(
        id: 'd-round',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        strokeWidth: 2,
        backgroundColor: '#ffdeeb',
        roundness: Roundness(type: 2), // proportional 0.25 -> rad=12.5
      );

      // Sharp top vertex (50, 0) is cut off by the rounded corner curve
      // (at t=0.5, the cubic Bezier midpoint is hRad/4 = 3.125 px below tip).
      expect(isPointInBasicShapeFill(rounded, const Point2D(50, 0)), isFalse);
      expect(
        distanceToBasicShape(rounded, const Point2D(50, 0)),
        closeTo(3.125, 1e-2),
      );
      expect(
        hitTestBasicShape(rounded, const Point2D(50, 0), threshold: 1),
        isFalse,
      );

      // Center (50, 50) is inside
      expect(isPointInBasicShapeFill(rounded, const Point2D(50, 50)), isTrue);
      expect(hitTestBasicShape(rounded, const Point2D(50, 50)), isTrue);
    });
  });

  group('Common element filtering and z-order', () {
    test('deleted elements are skipped unless includeDeleted is true', () {
      final deleted = ExcalidrawRectangleElement(
        id: 'r-del',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        backgroundColor: '#ffffff',
        isDeleted: true,
      );

      expect(hitTestBasicShape(deleted, const Point2D(50, 50)), isFalse);
      expect(
        hitTestBasicShape(deleted, const Point2D(50, 50), includeDeleted: true),
        isTrue,
      );
    });

    test('non-basic-shape elements return false or throw ArgumentError', () {
      final line = ExcalidrawLineElement(
        id: 'l1',
        x: 0,
        y: 0,
        points: const <Point2D>[Point2D(0, 0), Point2D(100, 100)],
      );

      expect(isBasicShapeElement(line), isFalse);
      expect(hitTestBasicShape(line, const Point2D(0, 0)), isFalse);
      expect(
        () => distanceToBasicShape(line, const Point2D(0, 0)),
        throwsArgumentError,
      );
      expect(
        () => isPointInBasicShapeFill(line, const Point2D(0, 0)),
        throwsArgumentError,
      );
    });

    test('hitTestBasicShapes returns topmost matching element', () {
      final bottom = ExcalidrawRectangleElement(
        id: 'bottom',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        backgroundColor: '#ff0000',
      );
      final top = ExcalidrawEllipseElement(
        id: 'top',
        x: 20,
        y: 20,
        width: 60,
        height: 60,
        backgroundColor: '#00ff00',
      );
      final deletedTop = ExcalidrawDiamondElement(
        id: 'deleted-top',
        x: 20,
        y: 20,
        width: 60,
        height: 60,
        backgroundColor: '#0000ff',
        isDeleted: true,
      );

      final elements = <ExcalidrawElement>[bottom, top, deletedTop];

      expect(hitTestBasicShapes(elements, const Point2D(50, 50))?.id, 'top');
      expect(hitTestBasicShapes(elements, const Point2D(10, 10))?.id, 'bottom');
      expect(hitTestBasicShapes(elements, const Point2D(200, 200)), isNull);
    });
  });
}
