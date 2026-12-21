import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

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

void _expectPointsNear(
  List<Point2D> actual,
  List<dynamic> expected, {
  double tol = 1e-6,
  String? reason,
}) {
  expect(actual.length, expected.length, reason: reason);
  for (var i = 0; i < actual.length; i++) {
    final pt = expected[i] as List<dynamic>;
    expect(
      actual[i].x,
      closeTo((pt[0] as num).toDouble(), tol),
      reason: '$reason [$i].x',
    );
    expect(
      actual[i].y,
      closeTo((pt[1] as num).toDouble(), tol),
      reason: '$reason [$i].y',
    );
  }
}

void main() {
  group('T3.04 BinaryHeap & elbow shape', () {
    test('BinaryHeap pops lowest score first and supports rescoreElement', () {
      final scores = <String, double>{'a': 10, 'b': 3, 'c': 7};
      final heap = BinaryHeap<String>((id) => scores[id]!)
        ..push('a')
        ..push('b')
        ..push('c');
      scores['c'] = 1;
      heap.rescoreElement('c');
      expect(heap.pop(), 'c');
      expect(heap.pop(), 'b');
      expect(heap.pop(), 'a');
      expect(heap.pop(), isNull);
    });

    test('generateElbowArrowShape produces M/L/Q rounded corner path', () {
      final d = generateElbowArrowShape(const <Point2D>[
        Point2D(0, 0),
        Point2D(100, 0),
        Point2D(100, 100),
      ]);
      expect(d, contains('M 0.0 0.0'));
      expect(d, contains('L 84.0 0.0'));
      expect(d, contains('Q 100.0 0.0, 100.0 16.0'));
      expect(d, contains('L 100.0 100.0'));
    });

    test('updateBoundElements re-routes elbow arrow when target moves', () {
      final src = ExcalidrawRectangleElement(
        id: 'src',
        x: 40,
        y: 40,
        width: 120,
        height: 80,
        boundElements: <BoundElement>[BoundElement(id: 'eb', type: 'arrow')],
      );
      final dst = ExcalidrawRectangleElement(
        id: 'dst',
        x: 280,
        y: 180,
        width: 140,
        height: 90,
        boundElements: <BoundElement>[BoundElement(id: 'eb', type: 'arrow')],
      );
      var eb = ExcalidrawArrowElement(
        id: 'eb',
        x: 165,
        y: 80,
        width: 110,
        height: 145,
        elbowed: true,
        points: const <Point2D>[Point2D(0, 0), Point2D(110, 145)],
      );
      eb = eb.copyWith(
        startBinding: calculateElbowFixedBinding(eb, src, isStart: true),
        endBinding: calculateElbowFixedBinding(eb, dst, isStart: false),
      );
      final movedDst = dst.copyWith(x: 360, y: 140);
      final updates = updateBoundElements(movedDst, <ExcalidrawElement>[
        src,
        movedDst,
        eb,
      ]);
      final updated = updates['eb']!;
      expect(updated.angle, 0);
      expect(updated.points.first, const Point2D(0, 0));
      expect(updated.points.length, greaterThanOrEqualTo(3));
      // Every segment must be orthogonal (horizontal or vertical).
      for (var i = 0; i < updated.points.length - 1; i++) {
        final a = updated.points[i];
        final b = updated.points[i + 1];
        final dx = (b.x - a.x).abs();
        final dy = (b.y - a.y).abs();
        expect(dx < 1e-6 || dy < 1e-6, isTrue);
      }
    });
  });

  group('T3.04 S0.12 Oracle Reference Parity', () {
    test('heading and all A* routing scenarios match reference.json', () {
      final refFile = File('spikes/s12_binding_elbow/reference.json');
      if (!refFile.existsSync()) {
        markTestSkipped(
          'spikes/s12_binding_elbow/reference.json is not present in CI.',
        );
        return;
      }

      final ref =
          jsonDecode(refFile.readAsStringSync()) as Map<String, dynamic>;

      // Heading cases
      final hp = ref['headingAndFixedPoint'] as Map<String, dynamic>;
      final hRect = ExcalidrawRectangleElement(
        id: 'h-rect',
        x: 100,
        y: 100,
        width: 120,
        height: 80,
      );
      final hRotRect = hRect.copyWith(
        id: 'h-rot-rect',
        angle: 40 * math.pi / 180,
      );
      final hDia = ExcalidrawDiamondElement(
        id: 'h-dia',
        x: 100,
        y: 100,
        width: 120,
        height: 80,
      );
      final headingInputs = <String, (ExcalidrawElement, Point2D)>{
        'rect-top': (hRect, const Point2D(160, 95)),
        'rect-right': (hRect, const Point2D(225, 140)),
        'rect-bottom': (hRect, const Point2D(160, 185)),
        'rect-left': (hRect, const Point2D(95, 140)),
        'rotRect-rightish': (hRotRect, const Point2D(220, 160)),
        'rotRect-topish': (hRotRect, const Point2D(180, 85)),
        'dia-outside-top': (hDia, const Point2D(160, 95)),
        'dia-outside-left': (hDia, const Point2D(95, 140)),
        'dia-inside-bottom-left': (hDia, const Point2D(115, 170)),
        'dia-inside-top-right': (hDia, const Point2D(205, 110)),
      };
      for (final rawCase in hp['headingCases'] as List<dynamic>) {
        final c = rawCase as Map<String, dynamic>;
        final name = c['name'] as String;
        final (el, pt) = headingInputs[name]!;
        final actual = headingForPointFromElement(
          el,
          elementAabbForElbow(el),
          pt,
        );
        final expected = c['heading'] as List<dynamic>;
        expect(actual.dx, (expected[0] as num).toInt(), reason: name);
        expect(actual.dy, (expected[1] as num).toInt(), reason: name);
      }

      // Routing scenarios
      final er = ref['elbowRouting'] as Map<String, dynamic>;

      // 1. Unbound
      final ebUnbound = ExcalidrawArrowElement(
        id: 'eb-unbound',
        x: 0,
        y: 0,
        elbowed: true,
        points: const <Point2D>[Point2D(-45, -100.1), Point2D(45, 99.9)],
      );
      final unboundG = routeElbowArrow(ebUnbound);
      final unboundRef = er['unbound'] as Map<String, dynamic>;
      expect(
        unboundG.first.x,
        closeTo((unboundRef['x'] as num).toDouble(), 1e-6),
      );
      expect(
        unboundG.first.y,
        closeTo((unboundRef['y'] as num).toDouble(), 1e-6),
      );
      _expectPointsNear(
        unboundG
            .map((p) => Point2D(p.x - unboundG.first.x, p.y - unboundG.first.y))
            .toList(),
        unboundRef['points'] as List<dynamic>,
        reason: 'unbound',
      );

      // 2. Bound + rotated 40°
      final ebRA = ExcalidrawRectangleElement(
        id: 'eb-rA',
        x: -150,
        y: -150,
        width: 100,
        height: 100,
      );
      final ebRB = ExcalidrawRectangleElement(
        id: 'eb-rB',
        x: 50,
        y: 50,
        width: 100,
        height: 100,
      );
      var ebBound = ExcalidrawArrowElement(
        id: 'eb-bound',
        x: -45,
        y: -100.1,
        elbowed: true,
        points: const <Point2D>[Point2D(0, 0), Point2D(90, 200)],
      );
      ebBound = ebBound.copyWith(
        startBinding: calculateElbowFixedBinding(ebBound, ebRA, isStart: true),
        endBinding: calculateElbowFixedBinding(ebBound, ebRB, isStart: false),
      );
      final boundG = routeElbowArrow(
        ebBound,
        startElement: ebRA,
        endElement: ebRB,
      );
      final boundRef = er['boundInitial'] as Map<String, dynamic>;
      _expectPointsNear(
        boundG
            .map((p) => Point2D(p.x - boundG.first.x, p.y - boundG.first.y))
            .toList(),
        boundRef['points'] as List<dynamic>,
        reason: 'boundInitial',
      );

      final ebRBRot = ebRB.copyWith(angle: 40 * math.pi / 180);
      ebBound = normalizeElbowArrowElement(ebBound, boundG);
      final boundRotG = routeElbowArrow(
        ebBound,
        startElement: ebRA,
        endElement: ebRBRot,
      );
      final boundRotRef = er['boundAfterRotate40'] as Map<String, dynamic>;
      _expectPointsNear(
        boundRotG
            .map(
              (p) => Point2D(p.x - boundRotG.first.x, p.y - boundRotG.first.y),
            )
            .toList(),
        boundRotRef['points'] as List<dynamic>,
        reason: 'boundAfterRotate40',
      );

      // 3. U-turn
      final u1 = ExcalidrawRectangleElement(
        id: 'u1',
        x: 200,
        y: 40,
        width: 120,
        height: 80,
      );
      final u2 = ExcalidrawRectangleElement(
        id: 'u2',
        x: 40,
        y: 200,
        width: 120,
        height: 80,
      );
      var ebU = ExcalidrawArrowElement(
        id: 'eb-u',
        x: 325,
        y: 80,
        elbowed: true,
        points: const <Point2D>[Point2D(0, 0), Point2D(-160, 160)],
      );
      ebU = ebU.copyWith(
        startBinding: calculateElbowFixedBinding(ebU, u1, isStart: true),
        endBinding: calculateElbowFixedBinding(ebU, u2, isStart: false),
      );
      final uG = routeElbowArrow(ebU, startElement: u1, endElement: u2);
      final uRef = er['uTurnInitial'] as Map<String, dynamic>;
      expect(uG.first.x, closeTo((uRef['x'] as num).toDouble(), 1e-6));
      expect(uG.first.y, closeTo((uRef['y'] as num).toDouble(), 1e-6));
      _expectPointsNear(
        uG.map((p) => Point2D(p.x - uG.first.x, p.y - uG.first.y)).toList(),
        uRef['points'] as List<dynamic>,
        reason: 'uTurn',
      );

      // 4. Close overlap
      final c1 = ExcalidrawRectangleElement(
        id: 'c1',
        x: 0,
        y: 0,
        width: 120,
        height: 80,
      );
      final c2 = ExcalidrawRectangleElement(
        id: 'c2',
        x: 130,
        y: 10,
        width: 120,
        height: 80,
      );
      var ebClose = ExcalidrawArrowElement(
        id: 'eb-close',
        x: 125,
        y: 40,
        elbowed: true,
        points: const <Point2D>[Point2D(0, 0), Point2D(0, 10)],
      );
      ebClose = ebClose.copyWith(
        startBinding: calculateElbowFixedBinding(ebClose, c1, isStart: true),
        endBinding: calculateElbowFixedBinding(ebClose, c2, isStart: false),
      );
      final closeG = routeElbowArrow(ebClose, startElement: c1, endElement: c2);
      final closeRef = er['closeOverlap'] as Map<String, dynamic>;
      expect(closeG.first.x, closeTo((closeRef['x'] as num).toDouble(), 1e-6));
      expect(closeG.first.y, closeTo((closeRef['y'] as num).toDouble(), 1e-6));
      _expectPointsNear(
        closeG
            .map((p) => Point2D(p.x - closeG.first.x, p.y - closeG.first.y))
            .toList(),
        closeRef['points'] as List<dynamic>,
        reason: 'closeOverlap',
      );

      // 5. Fixture 10 routed & after move
      final f10Src = ExcalidrawRectangleElement(
        id: 'eb-src',
        x: 40,
        y: 40,
        width: 120,
        height: 80,
      );
      final f10Dst = ExcalidrawRectangleElement(
        id: 'eb-dst',
        x: 280,
        y: 180,
        width: 140,
        height: 90,
      );
      var f10Arr = ExcalidrawArrowElement(
        id: 'eb-arr',
        x: 165,
        y: 80,
        elbowed: true,
        points: const <Point2D>[Point2D(0, 0), Point2D(110, 145)],
      );
      f10Arr = f10Arr.copyWith(
        startBinding: calculateElbowFixedBinding(f10Arr, f10Src, isStart: true),
        endBinding: calculateElbowFixedBinding(f10Arr, f10Dst, isStart: false),
      );
      final f10G = routeElbowArrow(
        f10Arr,
        startElement: f10Src,
        endElement: f10Dst,
      );
      final f10Ref = er['fixture10Routed'] as Map<String, dynamic>;
      _expectPointsNear(
        f10G
            .map((p) => Point2D(p.x - f10G.first.x, p.y - f10G.first.y))
            .toList(),
        f10Ref['points'] as List<dynamic>,
        reason: 'fixture10Routed',
      );

      final f10DstMoved = f10Dst.copyWith(x: 360, y: 140);
      final f10MoveG = routeElbowArrow(
        f10Arr,
        startElement: f10Src,
        endElement: f10DstMoved,
      );
      final f10MoveRef = er['fixture10AfterMove'] as Map<String, dynamic>;
      _expectPointsNear(
        f10MoveG
            .map((p) => Point2D(p.x - f10MoveG.first.x, p.y - f10MoveG.first.y))
            .toList(),
        f10MoveRef['points'] as List<dynamic>,
        reason: 'fixture10AfterMove',
      );
    });

    test('golden: 10_arrows_elbow_bound matches oracle drawables', () {
      final oracleFile = File(
        'test/fixtures/oracle/10_arrows_elbow_bound.oracle.json',
      );
      if (!oracleFile.existsSync()) {
        markTestSkipped('Corpus oracle output not generated.');
        return;
      }
      final raw = File('test/fixtures/10_arrows_elbow_bound.excalidraw')
          .readAsStringSync();
      final scene = SceneRestore.restoreSceneFromJsonString(raw);
      final oracle = OracleScene.fromFile(oracleFile);
      final byId = <String, ExcalidrawElement>{
        for (final el in scene.elements) el.id: el,
      };
      for (final oracleEl in oracle.elements) {
        final actual = generateElementDrawables(byId[oracleEl.id]!)
            .map(_toOracleDrawable)
            .toList();
        expect(
          actual,
          matchesOracleDrawables(oracleEl.drawables),
          reason: 'Elbow golden mismatch on ${oracleEl.id}',
        );
      }
    });
  });
}
