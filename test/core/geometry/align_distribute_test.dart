import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

ExcalidrawRectangleElement _rect(
  String id, {
  required double x,
  required double y,
  double width = 100,
  double height = 60,
  double angle = 0,
  bool locked = false,
  List<String> groupIds = const <String>[],
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: width,
  height: height,
  angle: angle,
  locked: locked,
  groupIds: groupIds,
);

void main() {
  group('Align & distribute geometry (T3.11)', () {
    test('all 6 alignments align edges and centers accurately', () {
      final a = _rect('a', x: 10, y: 20, width: 100, height: 40);
      final b = _rect('b', x: 150, y: 100, width: 60, height: 80);
      final c = _rect('c', x: 300, y: 50, width: 80, height: 120);
      final elements = <ExcalidrawElement>[a, b, c];

      // Left -> minX = 10.
      final left = computeAlignDeltas(elements, ElementAlignment.left);
      expect(left.containsKey('a'), isFalse);
      expect(left['b']!.$1, closeTo(-140, 1e-6));
      expect(left['c']!.$1, closeTo(-290, 1e-6));

      // Right -> maxX = 380.
      final right = computeAlignDeltas(elements, ElementAlignment.right);
      expect(right['a']!.$1, closeTo(270, 1e-6));
      expect(right['b']!.$1, closeTo(170, 1e-6));
      expect(right.containsKey('c'), isFalse);

      // Center horizontal -> common center X = (10 + 380) / 2 = 195.
      final centerH = computeAlignDeltas(
        elements,
        ElementAlignment.centerHorizontal,
      );
      expect(60 + centerH['a']!.$1, closeTo(195, 1e-6));
      expect(180 + centerH['b']!.$1, closeTo(195, 1e-6));
      expect(340 + centerH['c']!.$1, closeTo(195, 1e-6));

      // Top -> minY = 20.
      final top = computeAlignDeltas(elements, ElementAlignment.top);
      expect(top.containsKey('a'), isFalse);
      expect(top['b']!.$2, closeTo(-80, 1e-6));
      expect(top['c']!.$2, closeTo(-30, 1e-6));

      // Bottom -> maxY = 180.
      final bottom = computeAlignDeltas(elements, ElementAlignment.bottom);
      expect(bottom['a']!.$2, closeTo(120, 1e-6));
      expect(bottom.containsKey('b'), isFalse);
      expect(bottom['c']!.$2, closeTo(10, 1e-6));

      // Center vertical -> common center Y = (20 + 180) / 2 = 100.
      final centerV = computeAlignDeltas(
        elements,
        ElementAlignment.centerVertical,
      );
      expect(40 + centerV['a']!.$2, closeTo(100, 1e-6));
      expect(140 + centerV['b']!.$2, closeTo(100, 1e-6));
      expect(110 + centerV['c']!.$2, closeTo(100, 1e-6));
    });

    test('horizontal and vertical distribute produce equal gaps', () {
      final a = _rect('a', x: 0, y: 0, width: 40, height: 30);
      final b = _rect('b', x: 60, y: 50, width: 60, height: 40);
      final c = _rect('c', x: 300, y: 200, width: 40, height: 50);
      final elements = <ExcalidrawElement>[a, b, c];

      // Horizontal: totalSpan=340, sumWidths=140, gap=(340-140)/2=100.
      // 'b' should start at 0 + 40 + 100 = 140 (dx = 80).
      final distH = computeDistributeDeltas(
        elements,
        ElementDistribution.horizontal,
      );
      expect(distH.containsKey('a'), isFalse);
      expect(distH.containsKey('c'), isFalse);
      expect(distH['b']!.$1, closeTo(80, 1e-6));
      expect(distH['b']!.$2, closeTo(0, 1e-6));

      // Vertical: totalSpan=250, sumHeights=120, gap=(250-120)/2=65.
      // 'b' should start at 0 + 30 + 65 = 95 (dy = 45).
      final distV = computeDistributeDeltas(
        elements,
        ElementDistribution.vertical,
      );
      expect(distV.containsKey('a'), isFalse);
      expect(distV.containsKey('c'), isFalse);
      expect(distV['b']!.$1, closeTo(0, 1e-6));
      expect(distV['b']!.$2, closeTo(45, 1e-6));
    });

    test('align respects rotated bounds and treats groups as rigid units', () {
      final g1 = _rect(
        'g1',
        x: 100,
        y: 0,
        width: 40,
        height: 40,
        groupIds: ['g'],
      );
      final g2 = _rect(
        'g2',
        x: 160,
        y: 0,
        width: 40,
        height: 40,
        groupIds: ['g'],
      );
      final rotated = _rect(
        'r',
        x: 0,
        y: 100,
        width: 80,
        height: 40,
        angle: math.pi / 2,
      );
      final deltas = computeAlignDeltas(<ExcalidrawElement>[
        g1,
        g2,
        rotated,
      ], ElementAlignment.left);

      // Both group members move by the exact same delta, preserving 60px offset.
      expect(deltas['g1'], equals(deltas['g2']));
      final rotBounds = getElementBounds(rotated);
      expect(100 + deltas['g1']!.$1, closeTo(rotBounds.minX, 1e-6));
    });

    test('skips locked elements and guards minimum counts', () {
      final a = _rect('a', x: 0, y: 0);
      final locked = _rect('locked', x: 200, y: 200, locked: true);
      final b = _rect('b', x: 50, y: 100);

      expect(
        computeAlignDeltas(<ExcalidrawElement>[a], ElementAlignment.left),
        isEmpty,
      );
      expect(
        computeAlignDeltas(<ExcalidrawElement>[
          a,
          locked,
        ], ElementAlignment.left),
        isEmpty,
      );
      expect(
        computeDistributeDeltas(<ExcalidrawElement>[
          a,
          b,
        ], ElementDistribution.horizontal),
        isEmpty,
      );
    });

    test('controller align/distribute batch updates into 1 undo step', () {
      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            _rect('a', x: 0, y: 0, width: 40, height: 40),
            _rect('b', x: 50, y: 100, width: 40, height: 40),
            _rect('c', x: 200, y: 50, width: 40, height: 40),
          ],
        ),
      )..selectElements(const <String>['a', 'b', 'c']);

      expect(controller.canAlignSelection, isTrue);
      expect(controller.canDistributeSelection, isTrue);

      controller.alignSelectedElements(ElementAlignment.top);
      expect(controller.getElementById('b')!.y, closeTo(0, 1e-6));
      expect(controller.getElementById('c')!.y, closeTo(0, 1e-6));

      controller.distributeSelectedElements(ElementDistribution.horizontal);
      // 'a' at 0, 'c' at 200 -> 'b' centered at 100.
      expect(controller.getElementById('b')!.x, closeTo(100, 1e-6));

      // Undo distribute -> 'b' back at 50, still aligned at top y=0.
      expect(controller.undo(), isTrue);
      expect(controller.getElementById('b')!.x, closeTo(50, 1e-6));
      expect(controller.getElementById('b')!.y, closeTo(0, 1e-6));

      // Undo align -> 'b' back at (50, 100).
      expect(controller.undo(), isTrue);
      expect(controller.getElementById('b')!.x, closeTo(50, 1e-6));
      expect(controller.getElementById('b')!.y, closeTo(100, 1e-6));
    });
  });
}
