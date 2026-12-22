import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

ExcalidrawRectangleElement _rect(
  String id, {
  double x = 0,
  double y = 0,
  String? index,
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: 100,
  height: 100,
  backgroundColor: '#a5d8ff',
  index: index,
);

List<String> _orderedIds(List<ExcalidrawElement> elements) =>
    sortElementsByZOrder(elements).map((e) => e.id).toList();

void main() {
  group('Z-order fractional indexing (T3.08)', () {
    test(
      'syncInvalidIndices repairs missing, duplicate, and unsorted keys',
      () {
        final elements = <ExcalidrawElement>[
          _rect('a', index: 'a0'),
          _rect('b', index: 'a0'),
          _rect('c'),
          _rect('d', index: 'a2'),
        ];
        final synced = syncInvalidIndices(elements);
        for (var i = 0; i < synced.length; i++) {
          expect(isValidFractionalIndex(synced[i].index), isTrue);
          if (i > 0) {
            expect(
              synced[i - 1].index!.compareTo(synced[i].index!),
              lessThan(0),
            );
          }
        }
        expect(synced.first.index, equals('a0'));
        expect(synced.last.index, equals('a2'));
      },
    );

    test(
      'sendToBack, sendBackward, bringForward, bringToFront reorder cleanly',
      () {
        final controller =
            MiDrawController(
                initialScene: Scene(
                  elements: <ExcalidrawElement>[
                    _rect('a', index: 'a0'),
                    _rect('b', index: 'a1'),
                    _rect('c', index: 'a2'),
                    _rect('d', index: 'a3'),
                  ],
                ),
              )
              // Bring 'a' forward -> [b, a, c, d].
              ..selectElement('a')
              ..bringSelectedForward();
        expect(_orderedIds(controller.scene.elements), ['b', 'a', 'c', 'd']);

        // Bring 'a' to front -> [b, c, d, a].
        controller.bringSelectedToFront();
        expect(_orderedIds(controller.scene.elements), ['b', 'c', 'd', 'a']);

        // Send 'a' backward -> [b, c, a, d].
        controller.sendSelectedBackward();
        expect(_orderedIds(controller.scene.elements), ['b', 'c', 'a', 'd']);

        // Send 'a' to back -> [a, b, c, d].
        controller.sendSelectedToBack();
        expect(_orderedIds(controller.scene.elements), ['a', 'b', 'c', 'd']);

        // Already at back -> no-op.
        expect(controller.sendSelectedToBack(), isEmpty);
      },
    );

    test('bringForward and sendBackward skip non-overlapping elements in between', () {
      final controller =
          MiDrawController(
              initialScene: Scene(
                elements: <ExcalidrawElement>[
                  _rect('A', x: 0, y: 0, index: 'a0'),
                  _rect('other1', x: 500, y: 500, index: 'a1'),
                  _rect('other2', x: 700, y: 500, index: 'a2'),
                  _rect('B', x: 40, y: 40, index: 'a3'),
                  _rect('other3', x: 900, y: 500, index: 'a4'),
                  _rect('C', x: 60, y: 60, index: 'a5'),
                ],
              ),
            )
            // One bringForward on A jumps directly past overlapping B (skipping
            // other1 and other2 which do not overlap A).
            ..selectElement('A')
            ..bringSelectedForward();
      final afterForward = _orderedIds(controller.scene.elements);
      expect(afterForward.indexOf('A'), greaterThan(afterForward.indexOf('B')));
      expect(afterForward.indexOf('A'), lessThan(afterForward.indexOf('C')));

      // One sendBackward on C jumps directly behind overlapping A (skipping
      // other3 which does not overlap C).
      controller
        ..selectElement('C')
        ..sendSelectedBackward();
      final afterBackward = _orderedIds(controller.scene.elements);
      expect(afterBackward.indexOf('C'), lessThan(afterBackward.indexOf('A')));
    });

    test('bringForward and sendBackward skip non-overlapping elements in between', () {
      final controller =
          MiDrawController(
              initialScene: Scene(
                elements: <ExcalidrawElement>[
                  _rect('A', x: 0, y: 0, index: 'a0'),
                  _rect('other1', x: 500, y: 500, index: 'a1'),
                  _rect('other2', x: 700, y: 500, index: 'a2'),
                  _rect('B', x: 40, y: 40, index: 'a3'),
                  _rect('other3', x: 900, y: 500, index: 'a4'),
                  _rect('C', x: 60, y: 60, index: 'a5'),
                ],
              ),
            )
            // One bringForward on A jumps directly past overlapping B (skipping
            // other1 and other2 which do not overlap A).
            ..selectElement('A')
            ..bringSelectedForward();
      final afterForward = _orderedIds(controller.scene.elements);
      expect(afterForward.indexOf('A'), greaterThan(afterForward.indexOf('B')));
      expect(afterForward.indexOf('A'), lessThan(afterForward.indexOf('C')));

      // One sendBackward on C jumps directly behind overlapping A (skipping
      // other3 which does not overlap C).
      controller
        ..selectElement('C')
        ..sendSelectedBackward();
      final afterBackward = _orderedIds(controller.scene.elements);
      expect(afterBackward.indexOf('C'), lessThan(afterBackward.indexOf('A')));
    });

    test(
      'preserves relative order for multi-selection and survives round-trip',
      () {
        final controller =
            MiDrawController(
                initialScene: Scene(
                  elements: <ExcalidrawElement>[
                    _rect('a', index: 'a0'),
                    _rect('b', index: 'a1'),
                    _rect('c', index: 'a2'),
                    _rect('d', index: 'a3'),
                  ],
                ),
              )
              ..selectElements(const <String>['a', 'c'])
              ..bringSelectedToFront();
        expect(_orderedIds(controller.scene.elements), ['b', 'd', 'a', 'c']);

        // Verify JSON round-trip preserves exact fractional order.
        final json = controller.toJson();
        final reloaded = MiDrawController()..loadFromJson(json);
        expect(_orderedIds(reloaded.scene.elements), ['b', 'd', 'a', 'c']);

        // Undo restores previous z-order.
        expect(controller.undo(), isTrue);
        expect(_orderedIds(controller.scene.elements), ['a', 'b', 'c', 'd']);

        // Redo reapplies bringToFront.
        expect(controller.redo(), isTrue);
        expect(_orderedIds(controller.scene.elements), ['b', 'd', 'a', 'c']);
      },
    );

    test('hitTestAtPoint respects fractional index order on fixture 19', () {
      final file = File(
        'test/fixtures/19_zorder_fractional_indices.excalidraw',
      );
      if (!file.existsSync()) {
        markTestSkipped(
          'Fixture 19_zorder_fractional_indices.excalidraw not found.',
        );
        return;
      }
      final controller = MiDrawController()
        ..loadFromJson(file.readAsStringSync());

      // Fixture stores [z-3 (a2), z-1 (a0), z-2 (a0V)], so visual order is
      // z-1 (bottom), z-2 (middle), z-3 (top).
      expect(_orderedIds(controller.scene.elements), ['z-1', 'z-2', 'z-3']);

      // Point (120, 120) overlaps all 3 -> must hit topmost 'z-3'.
      final hitBefore = controller.hitTestAtPoint(const Point2D(120, 120));
      expect(hitBefore?.id, equals('z-3'));

      // Send z-3 to back -> 'z-2' is now on top at (120, 120).
      controller
        ..selectElement('z-3')
        ..sendSelectedToBack();
      expect(_orderedIds(controller.scene.elements), ['z-3', 'z-1', 'z-2']);
      final hitAfter = controller.hitTestAtPoint(const Point2D(120, 120));
      expect(hitAfter?.id, equals('z-2'));
    });

    testWidgets('bracket keyboard shortcuts reorder selected element', (
      WidgetTester tester,
    ) async {
      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            _rect('a', index: 'a0'),
            _rect('b', index: 'a1'),
            _rect('c', index: 'a2'),
          ],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: MiDrawCanvas(controller: controller, autofocus: true),
            ),
          ),
        ),
      );
      await tester.pump();

      controller.selectElement('a');
      await tester.pump();

      // ']' brings forward -> [b, a, c].
      await tester.sendKeyEvent(LogicalKeyboardKey.bracketRight);
      await tester.pump();
      expect(_orderedIds(controller.scene.elements), ['b', 'a', 'c']);

      // Ctrl+']' brings to front -> [b, c, a].
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.bracketRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(_orderedIds(controller.scene.elements), ['b', 'c', 'a']);

      // '[' sends backward -> [b, a, c].
      await tester.sendKeyEvent(LogicalKeyboardKey.bracketLeft);
      await tester.pump();
      expect(_orderedIds(controller.scene.elements), ['b', 'a', 'c']);

      // Ctrl+'[' sends to back -> [a, b, c].
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.bracketLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(_orderedIds(controller.scene.elements), ['a', 'b', 'c']);
    });
  });
}
