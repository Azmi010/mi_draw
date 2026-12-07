import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

void main() {
  group('getElementsInBounds (T2.11)', () {
    final r1 = ExcalidrawRectangleElement(
      id: 'r1',
      x: 0,
      y: 0,
      width: 50,
      height: 50,
    );
    final r2 = ExcalidrawRectangleElement(
      id: 'r2',
      x: 40,
      y: 40,
      width: 100,
      height: 100,
    );
    final deleted = ExcalidrawRectangleElement(
      id: 'r-del',
      x: 10,
      y: 10,
      width: 30,
      height: 30,
      isDeleted: true,
    );
    final opaque = ExcalidrawOpaqueElement.fromJson(<String, Object?>{
      'id': 'op1',
      'type': 'embeddable',
      'x': 0,
      'y': 0,
      'width': 50,
      'height': 50,
    });
    final elements = <ExcalidrawElement>[r1, r2, deleted, opaque];

    test('overlap mode selects intersecting active non-opaque elements', () {
      const box = Bounds(10, 10, 60, 60);
      final matched = getElementsInBounds(elements, box);
      expect(matched.map((e) => e.id).toList(), <String>['r1', 'r2']);
    });

    test('contain mode only selects fully enclosed elements', () {
      const box = Bounds(-5, -5, 60, 60);
      final matched = getElementsInBounds(
        elements,
        box,
        mode: MarqueeSelectionMode.contain,
      );
      expect(matched.map((e) => e.id).toList(), <String>['r1']);
    });

    test('includeDeleted includes deleted elements when requested', () {
      const box = Bounds(10, 10, 35, 35);
      final matched = getElementsInBounds(elements, box, includeDeleted: true);
      expect(matched.map((e) => e.id).toList(), <String>['r1', 'r-del']);
    });
  });
}
