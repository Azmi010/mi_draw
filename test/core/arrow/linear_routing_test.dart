import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

import '../../support/geometry_golden.dart';
import '../../support/oracle_reader.dart';

OracleDrawable _toOracleDrawable(Drawable drawable) => OracleDrawable(
  shape: drawable.shape,
  sets: drawable.sets
      .map(
        (s) => OracleOpSet(
          type: s.type.name,
          ops: s.ops.map((o) => OracleOp(op: o.op.name, data: o.data)).toList(),
          svgPathExact: '',
          svgPathRounded: '',
        ),
      )
      .toList(),
);

void main() {
  group('T3.03 Sharp and round arrow routing', () {
    test('getLinearRoutingMode distinguishes sharp, round, and elbow', () {
      final sharp = ExcalidrawArrowElement(
        id: 'sharp',
        x: 0,
        y: 0,
        points: const <Point2D>[Point2D(0, 0), Point2D(100, 0)],
      );
      final round = sharp.copyWith(
        id: 'round',
        roundness: Roundness(type: RoundnessType.proportionalRadius.jsonValue),
      );
      final elbow = sharp.copyWith(id: 'elbow', elbowed: true);

      expect(getLinearRoutingMode(sharp), LinearRoutingMode.sharp);
      expect(getLinearRoutingMode(round), LinearRoutingMode.round);
      expect(getLinearRoutingMode(elbow), LinearRoutingMode.elbow);
    });

    test(
      'resolveSharpOrRoundArrowPoints preserves interior vertices on move',
      () {
        final boxA = ExcalidrawRectangleElement(
          id: 'a',
          x: 0,
          y: 0,
          width: 100,
          height: 80,
          boundElements: <BoundElement>[BoundElement(id: 'arr', type: 'arrow')],
        );
        final boxB = ExcalidrawRectangleElement(
          id: 'b',
          x: 220,
          y: 0,
          width: 100,
          height: 80,
          boundElements: <BoundElement>[BoundElement(id: 'arr', type: 'arrow')],
        );
        final arrow = ExcalidrawArrowElement(
          id: 'arr',
          x: 105,
          y: 40,
          width: 110,
          height: 50,
          points: const <Point2D>[
            Point2D(0, 0),
            Point2D(55, -50),
            Point2D(110, 0),
          ],
          roundness: Roundness(
            type: RoundnessType.proportionalRadius.jsonValue,
          ),
          startBinding: PointBinding(elementId: 'a', focus: 0, gap: 5),
          endBinding: PointBinding(elementId: 'b', focus: 0, gap: 5),
        );

        final midGlobalBefore = Point2D(
          arrow.x + arrow.points[1].x,
          arrow.y + arrow.points[1].y,
        );

        final movedB = boxB.copyWith(x: 280, y: 60);
        final resolved = resolveSharpOrRoundArrowPoints(
          arrow,
          <String, ExcalidrawElement>{'a': boxA, 'b': movedB},
        );
        expect(resolved.points.first, const Point2D(0, 0));
        final midGlobalAfter = Point2D(
          resolved.x + resolved.points[1].x,
          resolved.y + resolved.points[1].y,
        );
        expect(midGlobalAfter.x, closeTo(midGlobalBefore.x, 1e-6));
        expect(midGlobalAfter.y, closeTo(midGlobalBefore.y, 1e-6));

        // Arrowhead tangent remains valid and finite after bound move.
        final headCoords = computeArrowheadCoordinates(
          resolved,
          isStart: false,
        );
        expect(headCoords, isNotNull);
        expect(headCoords!.every((v) => v.isFinite), isTrue);
      },
    );

    test('sharp uses linearPath and round uses curve drawables', () {
      final sharp = ExcalidrawArrowElement(
        id: 'sharp',
        x: 0,
        y: 0,
        width: 120,
        height: 40,
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(60, -40),
          Point2D(120, 0),
        ],
      );
      final round = sharp.copyWith(
        id: 'round',
        roundness: Roundness(type: RoundnessType.proportionalRadius.jsonValue),
      );

      final sharpDrawables = generateSharpOrRoundArrowDrawables(sharp);
      final roundDrawables = generateSharpOrRoundArrowDrawables(round);
      expect(sharpDrawables.first.shape, 'linearPath');
      expect(roundDrawables.first.shape, 'curve');
      expect(sharpDrawables.length, greaterThan(1));
      expect(roundDrawables.length, greaterThan(1));
    });

    test(
      'golden: 08_arrows_arrowheads & 09_arrows_bound_simple match oracle',
      () {
        for (final name in <String>[
          '08_arrows_arrowheads',
          '09_arrows_bound_simple',
        ]) {
          final oracleFile = File('test/fixtures/oracle/$name.oracle.json');
          if (!oracleFile.existsSync()) {
            markTestSkipped('Corpus oracle output not generated.');
            return;
          }
          final raw = File('test/fixtures/$name.excalidraw').readAsStringSync();
          final scene = SceneRestore.restoreSceneFromJsonString(raw);
          final oracle = OracleScene.fromFile(oracleFile);
          final byId = <String, ExcalidrawElement>{
            for (final element in scene.elements) element.id: element,
          };

          for (final oracleElement in oracle.elements) {
            final element = byId[oracleElement.id]!;
            final actual =
                element is ExcalidrawArrowElement && !(element.elbowed ?? false)
                ? generateSharpOrRoundArrowDrawables(element)
                      .map(_toOracleDrawable)
                      .toList()
                : generateElementDrawables(element)
                      .map(_toOracleDrawable)
                      .toList();
            expect(
              actual,
              matchesOracleDrawables(oracleElement.drawables),
              reason: 'Routing mismatch on $name/${oracleElement.id}',
            );
          }
        }
      },
    );
  });
}
