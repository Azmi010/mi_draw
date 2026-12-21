import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

void main() {
  group('T3.01 Bindable geometry (distance & intersection)', () {
    test('distanceToBindableElement for rectangle, diamond, and ellipse', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 100,
        height: 60,
      );
      expect(distanceToBindableElement(rect, const Point2D(150, 100)), 0.0);
      expect(
        distanceToBindableElement(rect, const Point2D(150, 90)),
        closeTo(10.0, 1e-6),
      );
      expect(
        distanceToBindableElement(rect, const Point2D(150, 120)),
        closeTo(20.0, 1e-6),
      );

      final diamond = ExcalidrawDiamondElement(
        id: 'd1',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
      );
      // Diamond top vertex is at (51, 0) due to Excalidraw getDiamondPoints +1.
      expect(
        distanceToBindableElement(diamond, const Point2D(51, 0)),
        closeTo(0.0, 1e-6),
      );

      final ellipse = ExcalidrawEllipseElement(
        id: 'e1',
        x: 0,
        y: 0,
        width: 200,
        height: 100,
      );
      expect(
        distanceToBindableElement(ellipse, const Point2D(200, 50)),
        closeTo(0.0, 1e-3),
      );
      expect(
        distanceToBindableElement(ellipse, const Point2D(210, 50)),
        closeTo(10.0, 1e-3),
      );
    });

    test('intersectElementWithLineSegment finds hits with offset', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 100,
        height: 100,
      );
      final hits = intersectElementWithLineSegment(
        rect,
        const Point2D(50, 150),
        const Point2D(250, 150),
        offset: 5,
      );
      expect(hits.length, 2);
      final xs = hits.map((p) => p.x).toList()..sort();
      expect(xs.first, closeTo(95, 1e-6));
      expect(xs.last, closeTo(205, 1e-6));
    });
  });

  group('T3.01 Target detection & guards', () {
    test('maxBindingGap scales with shape size and zoom', () {
      final smallRect = ExcalidrawRectangleElement(
        id: 'r-small',
        x: 0,
        y: 0,
        width: 40,
        height: 40,
      );
      expect(maxBindingGap(smallRect, 40, 40), closeTo(16.0, 1e-6));

      final largeRect = ExcalidrawRectangleElement(
        id: 'r-large',
        x: 0,
        y: 0,
        width: 200,
        height: 200,
      );
      expect(maxBindingGap(largeRect, 200, 200), closeTo(32.0, 1e-6));
      expect(
        maxBindingGap(largeRect, 200, 200, zoom: 0.25),
        closeTo(44.0, 1e-6),
      );
    });

    test('fallthrough skips interior of hollow shapes but binds solid', () {
      final hollow = ExcalidrawRectangleElement(
        id: 'hollow',
        x: 0,
        y: 0,
        width: 200,
        height: 200,
        fillStyle: FillStyle.hachure,
        backgroundColor: '#ff0000',
      );
      final solid = ExcalidrawRectangleElement(
        id: 'solid',
        x: 0,
        y: 0,
        width: 200,
        height: 200,
        backgroundColor: '#ff0000',
      );
      const center = Point2D(100, 100);
      expect(isBindingFallthroughEnabled(hollow), isTrue);
      expect(bindingBorderTest(hollow, center), isFalse);
      expect(bindingBorderTest(hollow, center, fullShape: true), isTrue);
      expect(isBindingFallthroughEnabled(solid), isFalse);
      expect(bindingBorderTest(solid, center), isTrue);
    });

    test('getHoveredElementForBinding picks topmost bindable element', () {
      final bottom = ExcalidrawRectangleElement(
        id: 'bottom',
        x: 0,
        y: 0,
        width: 200,
        height: 200,
        backgroundColor: '#eeeeee',
      );
      final top = ExcalidrawRectangleElement(
        id: 'top',
        x: 50,
        y: 50,
        width: 100,
        height: 100,
        backgroundColor: '#dddddd',
      );
      final deleted = ExcalidrawRectangleElement(
        id: 'deleted',
        x: 50,
        y: 50,
        width: 100,
        height: 100,
        backgroundColor: '#cccccc',
        isDeleted: true,
      );
      final locked = ExcalidrawRectangleElement(
        id: 'locked',
        x: 50,
        y: 50,
        width: 100,
        height: 100,
        backgroundColor: '#bbbbbb',
        locked: true,
      );

      final hovered = getHoveredElementForBinding(
        const Point2D(100, 100),
        <ExcalidrawElement>[bottom, top, deleted, locked],
      );
      expect(hovered?.id, 'top');
    });

    test('2-point vs 3-point same-target binding guard', () {
      final target = ExcalidrawRectangleElement(
        id: 'rect-1',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
      );
      final twoPointArrow = ExcalidrawArrowElement(
        id: 'arr-2pt',
        x: 0,
        y: 0,
        points: const <Point2D>[Point2D(0, 0), Point2D(100, 0)],
        startBinding: PointBinding(elementId: target.id, focus: 0, gap: 5),
      );
      expect(
        isLinearElementSimpleAndAlreadyBoundOnOppositeEdge(
          twoPointArrow,
          target,
          isStart: false,
        ),
        isTrue,
      );

      final threePointArrow = ExcalidrawArrowElement(
        id: 'arr-3pt',
        x: 0,
        y: 0,
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(50, -40),
          Point2D(100, 0),
        ],
        startBinding: PointBinding(elementId: target.id, focus: 0, gap: 5),
      );
      expect(
        isLinearElementSimpleAndAlreadyBoundOnOppositeEdge(
          threePointArrow,
          target,
          isStart: false,
        ),
        isFalse,
      );
    });
  });

  group('T3.01 FixedPoint & Elbow Helpers', () {
    test('normalizeFixedPoint coerces values near 0.5 to 0.5001', () {
      expect(
        normalizeFixedPoint(const Point2D(0.5, 0.25)),
        const Point2D(0.5001, 0.25),
      );
      expect(
        normalizeFixedPoint(const Point2D(0.49995, 0.50005)),
        const Point2D(0.5001, 0.5001),
      );
      expect(
        normalizeFixedPoint(const Point2D(0.2, 0.8)),
        const Point2D(0.2, 0.8),
      );
    });

    test(
      'avoidRectangularCorner snaps diagonal corners to edge extensions',
      () {
        final rect = ExcalidrawRectangleElement(
          id: 'r1',
          x: 100,
          y: 100,
          width: 100,
          height: 80,
        );
        final snappedTop = avoidRectangularCorner(rect, const Point2D(90, 90));
        expect(snappedTop, const Point2D(100, 95));

        final snappedLeft = avoidRectangularCorner(rect, const Point2D(90, 98));
        expect(snappedLeft, const Point2D(95, 100));
      },
    );

    test('bindArrowToTargets binds endpoints and updates boundElements', () {
      final rectA = ExcalidrawRectangleElement(
        id: 'rect-a',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
      );
      final rectB = ExcalidrawRectangleElement(
        id: 'rect-b',
        x: 200,
        y: 0,
        width: 100,
        height: 100,
      );
      final arrow = ExcalidrawArrowElement(
        id: 'arr-1',
        x: 105,
        y: 50,
        points: const <Point2D>[Point2D(0, 0), Point2D(90, 0)],
      );

      final result = bindArrowToTargets(arrow, <ExcalidrawElement>[
        rectA,
        rectB,
      ]);
      expect(result.arrow.startBinding?.elementId, 'rect-a');
      expect(result.arrow.endBinding?.elementId, 'rect-b');
      expect(result.arrow.startBinding?.gap, closeTo(5.0, 1e-6));
      expect(result.arrow.endBinding?.gap, closeTo(5.0, 1e-6));
      expect(
        result.updatedTargets['rect-a']?.boundElements?.map((b) => b.id),
        contains('arr-1'),
      );
      expect(
        result.updatedTargets['rect-b']?.boundElements?.map((b) => b.id),
        contains('arr-1'),
      );
    });
  });

  group('T3.01 S0.12 Oracle Reference Parity', () {
    test('matches spikes/s12_binding_elbow/reference.json when available', () {
      final refFile = File('spikes/s12_binding_elbow/reference.json');
      if (!refFile.existsSync()) {
        markTestSkipped(
          'spikes/s12_binding_elbow/reference.json is not present in CI.',
        );
        return;
      }

      final ref =
          jsonDecode(refFile.readAsStringSync()) as Map<String, dynamic>;
      final simple = ref['simpleBinding'] as Map<String, dynamic>;

      // 1. Rect -> Rect
      final boxA = ExcalidrawRectangleElement(
        id: 'box-a',
        x: 40,
        y: 80,
        width: 120,
        height: 70,
        roundness: Roundness(type: RoundnessType.adaptiveRadius.jsonValue),
      );
      final boxB = ExcalidrawRectangleElement(
        id: 'box-b',
        x: 280,
        y: 75,
        width: 110,
        height: 80,
      );
      final arrAB = ExcalidrawArrowElement(
        id: 'arr-ab',
        x: 166,
        y: 115,
        points: const <Point2D>[Point2D(0, 0), Point2D(108, 0)],
      );
      final sbStart = calculateFocusAndGap(arrAB, boxA, isStart: true);
      final sbEnd = calculateFocusAndGap(arrAB, boxB, isStart: false);
      final refRect =
          (simple['rectToRect'] as Map<String, dynamic>)['initial']
              as Map<String, dynamic>;
      final refRectStart = refRect['startBinding'] as Map<String, dynamic>;
      final refRectEnd = refRect['endBinding'] as Map<String, dynamic>;
      expect(
        sbStart.focus,
        closeTo((refRectStart['focus'] as num).toDouble(), 1e-9),
      );
      expect(
        sbStart.gap,
        closeTo((refRectStart['gap'] as num).toDouble(), 1e-9),
      );
      expect(
        sbEnd.focus,
        closeTo((refRectEnd['focus'] as num).toDouble(), 1e-9),
      );
      expect(sbEnd.gap, closeTo((refRectEnd['gap'] as num).toDouble(), 1e-9));

      // 2. Rect -> Diamond
      final r2 = ExcalidrawRectangleElement(
        id: 'r2',
        x: 40,
        y: 40,
        width: 120,
        height: 80,
      );
      final d2 = ExcalidrawDiamondElement(
        id: 'd2',
        x: 260,
        y: 140,
        width: 120,
        height: 100,
        roundness: Roundness(type: RoundnessType.proportionalRadius.jsonValue),
      );
      final arr2 = ExcalidrawArrowElement(
        id: 'arr-2',
        x: 165,
        y: 65,
        points: const <Point2D>[Point2D(0, 0), Point2D(100, 115)],
      );
      final dStart = calculateFocusAndGap(arr2, r2, isStart: true);
      final dEnd = calculateFocusAndGap(arr2, d2, isStart: false);
      final refDia =
          (simple['rectToDiamond'] as Map<String, dynamic>)['initial']
              as Map<String, dynamic>;
      final refDiaStart = refDia['startBinding'] as Map<String, dynamic>;
      final refDiaEnd = refDia['endBinding'] as Map<String, dynamic>;
      expect(
        dStart.focus,
        closeTo((refDiaStart['focus'] as num).toDouble(), 1e-9),
      );
      expect(dStart.gap, closeTo((refDiaStart['gap'] as num).toDouble(), 1e-9));
      expect(dEnd.focus, closeTo((refDiaEnd['focus'] as num).toDouble(), 1e-9));
      expect(dEnd.gap, closeTo((refDiaEnd['gap'] as num).toDouble(), 1e-3));

      // 3. Ellipse -> Rect
      final el3 = ExcalidrawEllipseElement(
        id: 'el3',
        x: 100,
        y: 100,
        width: 140,
        height: 90,
      );
      final r3 = ExcalidrawRectangleElement(
        id: 'r3',
        x: 320,
        y: 120,
        width: 100,
        height: 80,
      );
      final arr3 = ExcalidrawArrowElement(
        id: 'arr-3',
        x: 246,
        y: 145,
        points: const <Point2D>[Point2D(0, 0), Point2D(68, 15)],
      );
      final eStart = calculateFocusAndGap(arr3, el3, isStart: true);
      final eEnd = calculateFocusAndGap(arr3, r3, isStart: false);
      final refEl =
          (simple['ellipseToRect'] as Map<String, dynamic>)['initial']
              as Map<String, dynamic>;
      final refElStart = refEl['startBinding'] as Map<String, dynamic>;
      final refElEnd = refEl['endBinding'] as Map<String, dynamic>;
      expect(
        eStart.focus,
        closeTo((refElStart['focus'] as num).toDouble(), 1e-9),
      );
      expect(eStart.gap, closeTo((refElStart['gap'] as num).toDouble(), 1e-3));
      expect(eEnd.focus, closeTo((refElEnd['focus'] as num).toDouble(), 1e-9));

      // 4. Rotated focus quirk
      final rotBox = ExcalidrawRectangleElement(
        id: 'rot-box',
        x: 100,
        y: 100,
        width: 160,
        height: 80,
        angle: math.pi / 4,
      );
      final arrRot = ExcalidrawArrowElement(
        id: 'arr-rot',
        x: 300,
        y: 140,
        points: const <Point2D>[Point2D(0, 0), Point2D(-80, -20)],
      );
      final rotEnd = calculateFocusAndGap(arrRot, rotBox, isStart: false);
      final refRot = simple['rotatedFocusQuirk'] as Map<String, dynamic>;
      final refRotEnd = refRot['endBinding'] as Map<String, dynamic>;
      expect(
        rotEnd.focus,
        closeTo((refRotEnd['focus'] as num).toDouble(), 1e-9),
      );
      expect(rotEnd.gap, closeTo((refRotEnd['gap'] as num).toDouble(), 1e-9));
    });
  });
}
