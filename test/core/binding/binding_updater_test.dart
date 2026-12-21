import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

void main() {
  group('T3.02 Binding updater (move, resize, rotate)', () {
    test('updateBoundElements tracks move of rect, diamond, and ellipse', () {
      final rect = ExcalidrawRectangleElement(
        id: 'rect-a',
        x: 0,
        y: 0,
        width: 100,
        height: 80,
        boundElements: <BoundElement>[BoundElement(id: 'arr-1', type: 'arrow')],
      );
      final target = ExcalidrawRectangleElement(
        id: 'rect-b',
        x: 200,
        y: 0,
        width: 100,
        height: 80,
        boundElements: <BoundElement>[BoundElement(id: 'arr-1', type: 'arrow')],
      );
      final arrow = ExcalidrawArrowElement(
        id: 'arr-1',
        x: 105,
        y: 40,
        width: 90,
        points: const <Point2D>[Point2D(0, 0), Point2D(90, 0)],
        startBinding: PointBinding(elementId: 'rect-a', focus: 0, gap: 5),
        endBinding: PointBinding(elementId: 'rect-b', focus: 0, gap: 5),
      );

      final movedTarget = target.copyWith(x: 250, y: 100);
      final updates = updateBoundElements(movedTarget, <ExcalidrawElement>[
        rect,
        movedTarget,
        arrow,
      ]);
      expect(updates, contains('arr-1'));
      final updatedArrow = updates['arr-1']!;
      expect(updatedArrow.points.first, const Point2D(0, 0));
      final endGlobal = Point2D(
        updatedArrow.x + updatedArrow.points.last.x,
        updatedArrow.y + updatedArrow.points.last.y,
      );
      expect(endGlobal.x, greaterThan(195));
      expect(endGlobal.y, greaterThan(40));
    });

    test('simultaneouslyUpdated skips arrows moving with their target', () {
      final rect = ExcalidrawRectangleElement(
        id: 'rect-a',
        x: 0,
        y: 0,
        width: 100,
        height: 80,
        boundElements: <BoundElement>[BoundElement(id: 'arr-1', type: 'arrow')],
      );
      final arrow = ExcalidrawArrowElement(
        id: 'arr-1',
        x: 105,
        y: 40,
        width: 90,
        points: const <Point2D>[Point2D(0, 0), Point2D(90, 0)],
        startBinding: PointBinding(elementId: 'rect-a', focus: 0, gap: 5),
      );

      final updates = updateBoundElements(
        rect.copyWith(x: 50, y: 50),
        <ExcalidrawElement>[rect.copyWith(x: 50, y: 50), arrow],
        simultaneouslyUpdated: <String>{'rect-a', 'arr-1'},
      );
      expect(updates, isEmpty);
    });

    test('maybeCalculateNewGapWhenScaling scales and clamps gap', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
      );
      expect(maybeCalculateNewGapWhenScaling(rect, 10, 200, 200), 20);
      expect(maybeCalculateNewGapWhenScaling(rect, 10, 5, 5), 1);
      expect(maybeCalculateNewGapWhenScaling(rect, 10, 500, 500), 32);
    });

    test('updateBoundPoint re-snaps elbow fixedPoint after resize drift', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
      );
      final arrow = ExcalidrawArrowElement(
        id: 'eb',
        x: 105,
        y: 50,
        width: 100,
        elbowed: true,
        points: const <Point2D>[Point2D(0, 0), Point2D(100, 0)],
        startBinding: PointBinding(
          elementId: 'r',
          fixedPoint: const Point2D(1.02, 0.5),
        ),
      );
      final resized = rect.copyWith(width: 200);
      final pt = updateBoundPoint(arrow, true, arrow.startBinding!, resized);
      expect(
        distanceToBindableElement(resized, pt),
        closeTo(fixedBindingDistance, 0.1),
      );
    });
  });

  group('T3.02 Binding lifecycle (duplicate, delete, bind/unbind)', () {
    test(
      'fixBindingsAfterDuplication remaps internal pair and drops dangling',
      () {
        final rectA = ExcalidrawRectangleElement(
          id: 'a',
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          boundElements: <BoundElement>[BoundElement(id: 'arr', type: 'arrow')],
        );
        final arrow = ExcalidrawArrowElement(
          id: 'arr',
          x: 105,
          y: 50,
          width: 90,
          points: const <Point2D>[Point2D(0, 0), Point2D(90, 0)],
          startBinding: PointBinding(elementId: 'a', focus: 0, gap: 5),
          endBinding: PointBinding(elementId: 'b', focus: 0, gap: 5),
        );

        final originals = <ExcalidrawElement>[rectA, arrow];
        final copies = <ExcalidrawElement>[
          rectA.duplicateWith(
            id: 'a2',
            x: 20,
            y: 20,
            seed: 1,
            version: 1,
            versionNonce: 1,
            updated: 1,
          ),
          arrow.duplicateWith(
            id: 'arr2',
            x: 125,
            y: 70,
            seed: 2,
            version: 1,
            versionNonce: 2,
            updated: 1,
          ),
        ];
        final fixed = fixBindingsAfterDuplication(
          originals,
          copies,
          <String, String>{'a': 'a2', 'arr': 'arr2'},
        );
        final fixedA = fixed[0];
        final fixedArr = fixed[1] as ExcalidrawArrowElement;
        expect(fixedA.boundElements?.map((b) => b.id).toList(), <String>[
          'arr2',
        ]);
        expect(fixedArr.startBinding?.elementId, 'a2');
        // 'b' was not duplicated, so endBinding must be cleared.
        expect(fixedArr.endBinding, isNull);
      },
    );

    test(
      'fixBindingsAfterDeletion removes dangling refs in both directions',
      () {
        final rectA = ExcalidrawRectangleElement(
          id: 'a',
          x: 0,
          y: 0,
          width: 100,
          height: 100,
          boundElements: <BoundElement>[BoundElement(id: 'arr', type: 'arrow')],
        );
        final rectB = ExcalidrawRectangleElement(
          id: 'b',
          x: 200,
          y: 0,
          width: 100,
          height: 100,
          boundElements: <BoundElement>[BoundElement(id: 'arr', type: 'arrow')],
        );
        final arrow = ExcalidrawArrowElement(
          id: 'arr',
          x: 105,
          y: 50,
          width: 90,
          points: const <Point2D>[Point2D(0, 0), Point2D(90, 0)],
          startBinding: PointBinding(elementId: 'a', focus: 0, gap: 5),
          endBinding: PointBinding(elementId: 'b', focus: 0, gap: 5),
        );

        final afterDeleteShape = fixBindingsAfterDeletion(
          <ExcalidrawElement>[rectA, rectB, arrow],
          <String>{'a'},
        );
        expect(afterDeleteShape.affectedIds, contains('arr'));
        final arrowAfter =
            afterDeleteShape.elements[2] as ExcalidrawArrowElement;
        expect(arrowAfter.startBinding, isNull);
        expect(arrowAfter.endBinding?.elementId, 'b');

        final afterDeleteArrow = fixBindingsAfterDeletion(
          <ExcalidrawElement>[rectA, rectB, arrow],
          <String>{'arr'},
        );
        expect(afterDeleteArrow.affectedIds, containsAll(<String>['a', 'b']));
        expect(afterDeleteArrow.elements[0].boundElements, isNull);
        expect(afterDeleteArrow.elements[1].boundElements, isNull);
      },
    );

    test('bindOrUnbindLinearElement handles shaft drag vs elbow lock', () {
      final rectA = ExcalidrawRectangleElement(
        id: 'a',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        boundElements: <BoundElement>[BoundElement(id: 'arr', type: 'arrow')],
      );
      final farSimpleArrow = ExcalidrawArrowElement(
        id: 'arr',
        x: 400,
        y: 400,
        width: 90,
        points: const <Point2D>[Point2D(0, 0), Point2D(90, 0)],
        startBinding: PointBinding(elementId: 'a', focus: 0, gap: 5),
      );

      final simpleResult = bindOrUnbindLinearElement(
        farSimpleArrow,
        <ExcalidrawElement>[rectA, farSimpleArrow],
      );
      expect(simpleResult.arrow.startBinding, isNull);
      expect(simpleResult.updatedTargets['a']?.boundElements, isNull);

      final farElbowArrow = farSimpleArrow.copyWith(elbowed: true);
      final elbowResult = bindOrUnbindLinearElement(
        farElbowArrow,
        <ExcalidrawElement>[rectA, farElbowArrow],
      );
      expect(elbowResult.arrow.startBinding?.elementId, 'a');
    });
  });

  group('T3.02 S0.12 Oracle Reference Parity', () {
    test('matches afterMove, afterResize, afterRotate from reference.json', () {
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

      // 1. Rect -> Rect move & resize
      final boxA = ExcalidrawRectangleElement(
        id: 'box-a',
        x: 40,
        y: 80,
        width: 120,
        height: 70,
        roundness: Roundness(type: RoundnessType.adaptiveRadius.jsonValue),
        boundElements: <BoundElement>[
          BoundElement(id: 'arr-ab', type: 'arrow'),
        ],
      );
      final boxB = ExcalidrawRectangleElement(
        id: 'box-b',
        x: 280,
        y: 75,
        width: 110,
        height: 80,
        boundElements: <BoundElement>[
          BoundElement(id: 'arr-ab', type: 'arrow'),
        ],
      );
      var arrAB = ExcalidrawArrowElement(
        id: 'arr-ab',
        x: 166,
        y: 115,
        width: 108,
        points: const <Point2D>[Point2D(0, 0), Point2D(108, 0)],
      );
      final sbStart = calculateFocusAndGap(arrAB, boxA, isStart: true);
      final sbEnd = calculateFocusAndGap(arrAB, boxB, isStart: false);
      arrAB = arrAB.copyWith(startBinding: sbStart, endBinding: sbEnd);

      final boxBMoved = boxB.copyWith(x: 320, y: 135);
      final moveUpdates = updateBoundElements(boxBMoved, <ExcalidrawElement>[
        boxA,
        boxBMoved,
        arrAB,
      ]);
      arrAB = moveUpdates['arr-ab']!;
      final refMove =
          (simple['rectToRect'] as Map<String, dynamic>)['afterMove']
              as Map<String, dynamic>;
      expect(arrAB.x, closeTo((refMove['x'] as num).toDouble(), 1e-6));
      expect(arrAB.y, closeTo((refMove['y'] as num).toDouble(), 1e-6));
      final movePts = refMove['points'] as List<dynamic>;
      for (var i = 0; i < movePts.length; i++) {
        final pt = movePts[i] as List<dynamic>;
        expect(arrAB.points[i].x, closeTo((pt[0] as num).toDouble(), 1e-6));
        expect(arrAB.points[i].y, closeTo((pt[1] as num).toDouble(), 1e-6));
      }

      // 2. Rect -> Rect resize
      final resizeUpdates = updateBoundElements(
        boxBMoved,
        <ExcalidrawElement>[boxA, boxBMoved, arrAB],
        newSize: (220, 160),
      );
      final arrResized = resizeUpdates['arr-ab']!;
      final refResize =
          (simple['rectToRect'] as Map<String, dynamic>)['afterResize']
              as Map<String, dynamic>;
      final refResizeEnd = refResize['endBinding'] as Map<String, dynamic>;
      expect(
        arrResized.endBinding!.gap,
        closeTo((refResizeEnd['gap'] as num).toDouble(), 1e-6),
      );
      expect(arrResized.x, closeTo((refResize['x'] as num).toDouble(), 1e-6));
      expect(arrResized.y, closeTo((refResize['y'] as num).toDouble(), 1e-6));
      final resizePts = refResize['points'] as List<dynamic>;
      for (var i = 0; i < resizePts.length; i++) {
        final pt = resizePts[i] as List<dynamic>;
        expect(
          arrResized.points[i].x,
          closeTo((pt[0] as num).toDouble(), 1e-6),
        );
        expect(
          arrResized.points[i].y,
          closeTo((pt[1] as num).toDouble(), 1e-6),
        );
      }

      // 3. Rect -> Diamond rotate
      final r2 = ExcalidrawRectangleElement(
        id: 'r2',
        x: 40,
        y: 40,
        width: 120,
        height: 80,
        boundElements: <BoundElement>[BoundElement(id: 'arr-2', type: 'arrow')],
      );
      final d2 = ExcalidrawDiamondElement(
        id: 'd2',
        x: 260,
        y: 140,
        width: 120,
        height: 100,
        roundness: Roundness(type: RoundnessType.proportionalRadius.jsonValue),
        boundElements: <BoundElement>[BoundElement(id: 'arr-2', type: 'arrow')],
      );
      var arr2 = ExcalidrawArrowElement(
        id: 'arr-2',
        x: 165,
        y: 65,
        width: 100,
        height: 115,
        points: const <Point2D>[Point2D(0, 0), Point2D(100, 115)],
      );
      arr2 = arr2.copyWith(
        startBinding: calculateFocusAndGap(arr2, r2, isStart: true),
        endBinding: calculateFocusAndGap(arr2, d2, isStart: false),
      );
      final d2Moved = d2.copyWith(x: 300, y: 80);
      final moveEnd = updateBoundPoint(arr2, false, arr2.endBinding!, d2Moved);
      arr2 = arr2.copyWith(
        points: <Point2D>[
          const Point2D(0, 0),
          Point2D(moveEnd.x - arr2.x, moveEnd.y - arr2.y),
        ],
      );
      final d2Rot = d2Moved.copyWith(angle: 0.5);
      final rotEnd = updateBoundPoint(arr2, false, arr2.endBinding!, d2Rot);
      final rotStart = updateBoundPoint(arr2, true, arr2.startBinding!, r2);
      final refDiaRot =
          (simple['rectToDiamond'] as Map<String, dynamic>)['afterRotate']
              as Map<String, dynamic>;
      expect(rotStart.x, closeTo((refDiaRot['x'] as num).toDouble(), 1e-2));
      expect(rotStart.y, closeTo((refDiaRot['y'] as num).toDouble(), 1e-2));
      final diaRotPts = refDiaRot['points'] as List<dynamic>;
      final endPtRef = diaRotPts[1] as List<dynamic>;
      expect(
        rotEnd.x - rotStart.x,
        closeTo((endPtRef[0] as num).toDouble(), 1e-2),
      );
      expect(
        rotEnd.y - rotStart.y,
        closeTo((endPtRef[1] as num).toDouble(), 1e-2),
      );
    });
  });
}
