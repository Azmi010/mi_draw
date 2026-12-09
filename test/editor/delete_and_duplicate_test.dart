import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('Delete and duplicate (T2.23)', () {
    test('deleteSelectedElements soft-deletes unlocked elements and clears selection', () {
      var nowMs = 1000;
      final controller = MiDrawController(
        random: math.Random(1),
        clock: () => nowMs += 50,
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'r1',
              x: 10,
              y: 10,
              width: 80,
              height: 60,
              versionNonce: 111,
              updated: 100,
            ),
            ExcalidrawRectangleElement(
              id: 'r2-locked',
              x: 100,
              y: 10,
              width: 80,
              height: 60,
              locked: true,
              versionNonce: 222,
              updated: 100,
            ),
            ExcalidrawEllipseElement(
              id: 'e1-unselected',
              x: 200,
              y: 10,
              width: 80,
              height: 60,
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);

      controller.selectElements(const <String>['r1', 'r2-locked']);
      final deleted = controller.deleteSelectedElements();

      expect(deleted.map((e) => e.id), const <String>['r1']);
      final r1 = controller.getElementById('r1', includeDeleted: true)!;
      expect(r1.isDeleted, isTrue);
      expect(r1.version, 2);
      expect(r1.versionNonce, isNot(111));
      expect(r1.updated, 1050);

      final locked = controller.getElementById('r2-locked')!;
      expect(locked.isDeleted, isFalse);
      expect(locked.version, 1);

      expect(controller.selectedElementIds, const <String>{'r2-locked'});
      expect(controller.getElementById('e1-unselected')!.isDeleted, isFalse);
    });

    test('duplicateSelectedElements clones with fresh ids/seeds/indices and selects copies', () {
      var nowMs = 5000;
      final controller = MiDrawController(
        random: math.Random(9),
        clock: () => nowMs += 100,
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'r1',
              x: 20,
              y: 30,
              width: 100,
              height: 60,
              strokeColor: '#e03131',
              backgroundColor: '#ffc9c9',
              seed: 123,
              index: 'a0',
              version: 4,
              boundElements: <BoundElement>[
                BoundElement(id: 'a1', type: BoundElementType.arrow.jsonValue),
              ],
            ),
            ExcalidrawTextElement(
              id: 't1',
              x: 40,
              y: 45,
              width: 60,
              height: 25,
              text: 'Hi',
              originalText: 'Hi',
              fontFamily: 7,
              seed: 456,
              index: 'a1',
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);

      controller.selectElements(const <String>['r1', 't1']);
      final copies = controller.duplicateSelectedElements(
        offsetX: 24,
        offsetY: 24,
      );

      expect(copies, hasLength(2));
      expect(controller.scene.activeElements, hasLength(4));

      final rCopy = copies[0] as ExcalidrawRectangleElement;
      expect(rCopy.id, isNot('r1'));
      expect(rCopy.seed, isNot(123));
      expect(rCopy.x, 44);
      expect(rCopy.y, 54);
      expect(rCopy.strokeColor, '#e03131');
      expect(rCopy.backgroundColor, '#ffc9c9');
      expect(rCopy.version, 1);
      expect(rCopy.updated, 5100);
      expect(rCopy.boundElements, isNull);
      expect(rCopy.index, 'a2');

      final tCopy = copies[1] as ExcalidrawTextElement;
      expect(tCopy.id, isNot('t1'));
      expect(tCopy.text, 'Hi');
      expect(tCopy.fontFamily, 7);
      expect(tCopy.x, 64);
      expect(tCopy.y, 69);
      expect(tCopy.index, 'a3');

      expect(controller.selectedElementIds, <String>{rCopy.id, tCopy.id});
    });

    test('delete and duplicate are no-ops in viewModeEnabled', () {
      final controller = MiDrawController(
        initialEditorState: EditorState(viewModeEnabled: true),
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'r1',
              x: 0,
              y: 0,
              width: 50,
              height: 50,
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);
      controller.selectElement('r1');

      expect(controller.duplicateSelectedElements(), isEmpty);
      expect(controller.deleteSelectedElements(), isEmpty);
      expect(controller.scene.activeElements, hasLength(1));
    });

    testWidgets(
      'MiDrawCanvas handles Delete/Backspace and Ctrl+D shortcuts, except during text edit',
      (tester) async {
        final controller = MiDrawController(
          initialScene: Scene(
            elements: <ExcalidrawElement>[
              ExcalidrawRectangleElement(
                id: 'r1',
                x: 20,
                y: 20,
                width: 80,
                height: 60,
              ),
              ExcalidrawTextElement(
                id: 't1',
                x: 150,
                y: 20,
                width: 60,
                height: 25,
                text: 'Edit me',
                originalText: 'Edit me',
              ),
            ],
          ),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MiDrawCanvas(controller: controller, autofocus: true),
            ),
          ),
        );
        await tester.pump();

        controller.selectElement('r1');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();

        expect(controller.scene.activeElements, hasLength(3));
        expect(controller.selectedElementIds, hasLength(1));
        expect(controller.selectedElementIds.first, isNot('r1'));

        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pump();
        expect(controller.scene.activeElements, hasLength(2));
        expect(controller.hasSelection, isFalse);

        // When editing text inline, Backspace/Delete must NOT delete the element.
        controller
          ..selectElement('t1')
          ..setEditingElement('t1');
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pump();
        expect(controller.getElementById('t1'), isNotNull);
      },
    );
  });
}
