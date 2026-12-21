import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('T3.06 Container text (shapes & arrows)', () {
    test('getBoundTextMaxWidth matches Excalidraw formulas', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r',
        x: 0,
        y: 0,
        width: 200,
        height: 100,
      );
      final ellipse = ExcalidrawEllipseElement(
        id: 'e',
        x: 0,
        y: 0,
        width: 200,
        height: 100,
      );
      final diamond = ExcalidrawDiamondElement(
        id: 'd',
        x: 0,
        y: 0,
        width: 200,
        height: 100,
      );
      final tiny = ExcalidrawDiamondElement(
        id: 't',
        x: 0,
        y: 0,
        width: 20,
        height: 20,
      );

      expect(getBoundTextMaxWidth(rect), closeTo(190, 1e-6));
      expect(
        getBoundTextMaxWidth(ellipse),
        closeTo(200 / math.sqrt2 - 10, 1e-6),
      );
      expect(getBoundTextMaxWidth(diamond), closeTo(90, 1e-6));
      expect(getBoundTextMaxWidth(tiny), 12);
    });

    test(
      'positionBoundText centers text inside shape and on arrow midpoint',
      () {
        final rect = ExcalidrawRectangleElement(
          id: 'r',
          x: 100,
          y: 50,
          width: 200,
          height: 100,
          angle: 0.4,
        );
        final label = createBoundTextElement(
          container: rect,
          id: 't-r',
          seed: 1,
          updated: 1,
          versionNonce: 1,
          text: 'Hello',
        );
        expect(label.containerId, 'r');
        expect(label.angle, closeTo(0.4, 1e-9));
        expect(label.x + label.width / 2, closeTo(200, 1e-6));
        expect(label.y + label.height / 2, closeTo(100, 1e-6));

        final arrow = ExcalidrawArrowElement(
          id: 'a',
          x: 100,
          y: 100,
          width: 200,
          height: 40,
          points: const <Point2D>[Point2D(0, 0), Point2D(200, 40)],
        );
        final arrowLabel = createBoundTextElement(
          container: arrow,
          id: 't-a',
          seed: 2,
          updated: 1,
          versionNonce: 2,
          text: 'Next',
        );
        expect(arrowLabel.containerId, 'a');
        expect(arrowLabel.angle, 0);
        expect(arrowLabel.x + arrowLabel.width / 2, closeTo(200, 1e-6));
        expect(arrowLabel.y + arrowLabel.height / 2, closeTo(120, 1e-6));
      },
    );

    test('moving shape moves its label, bound arrow, and arrow label', () {
      final rectA = ExcalidrawRectangleElement(
        id: 'a',
        x: 0,
        y: 0,
        width: 100,
        height: 80,
      );
      final rectB = ExcalidrawRectangleElement(
        id: 'b',
        x: 240,
        y: 0,
        width: 100,
        height: 80,
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[rectA, rectB]),
      );
      final arrow = controller.addArrowWithBindings(
        ExcalidrawArrowElement(
          id: 'arr',
          x: 105,
          y: 40,
          width: 130,
          points: const <Point2D>[Point2D(0, 0), Point2D(130, 0)],
        ),
      );
      final shapeLabel = controller.openOrCreateContainerText(
        'b',
        initialText: 'Target',
        startEditing: false,
      )!;
      final arrowLabel = controller.openOrCreateContainerText(
        arrow.id,
        initialText: 'Flow',
        startEditing: false,
      )!;

      final shapeLabelBeforeX = shapeLabel.x;
      final arrowLabelBeforeX = arrowLabel.x;

      controller.moveElements(<String>['b'], dx: 80, dy: 40);

      final shapeLabelAfter = controller.getElementById(shapeLabel.id)!;
      final arrowLabelAfter = controller.getElementById(arrowLabel.id)!;
      expect(shapeLabelAfter.x, closeTo(shapeLabelBeforeX + 80, 1e-6));
      expect(shapeLabelAfter.y, closeTo(shapeLabel.y + 40, 1e-6));
      expect(arrowLabelAfter.x, greaterThan(arrowLabelBeforeX + 20));
    });

    test(
      'deleting container clears dangling containerId on surviving text',
      () {
        final rect = ExcalidrawRectangleElement(
          id: 'r',
          x: 0,
          y: 0,
          width: 120,
          height: 80,
        );
        final controller = MiDrawController(
          initialScene: Scene(elements: <ExcalidrawElement>[rect]),
        );
        final label = controller.openOrCreateContainerText(
          'r',
          initialText: 'Box',
          startEditing: false,
        )!;

        controller.deleteElements(<String>['r']);
        final surviving =
            controller.getElementById(label.id)! as ExcalidrawTextElement;
        expect(surviving.containerId, isNull);
      },
    );

    test('round-trips fixture 15_text_containers_and_arrow_labels', () {
      final file = File(
        'test/fixtures/15_text_containers_and_arrow_labels.excalidraw',
      );
      if (!file.existsSync()) {
        markTestSkipped('Fixture 15 not available.');
        return;
      }
      final scene = SceneRestore.restoreSceneFromJsonString(
        file.readAsStringSync(),
      );
      final roundTripped = Scene.fromJsonString(scene.toJsonString());
      final boundTexts = roundTripped.elements
          .whereType<ExcalidrawTextElement>()
          .where((t) => t.containerId != null)
          .toList();
      expect(boundTexts, isNotEmpty);
    });

    testWidgets('double-tapping rectangle opens bound label text editor', (
      tester,
    ) async {
      final rect = ExcalidrawRectangleElement(
        id: 'rect-1',
        x: 100,
        y: 100,
        width: 160,
        height: 100,
        backgroundColor: '#eeeeee',
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[rect]),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: MiDrawCanvas(
                controller: controller,
                config: const MiDrawConfig(showToolbar: false),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(180, 150));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(const Offset(180, 150));
      await tester.pumpAndSettle();

      final editingId = controller.editingElementId;
      expect(editingId, isNotNull);
      final textEl =
          controller.getElementById(editingId!)! as ExcalidrawTextElement;
      expect(textEl.containerId, 'rect-1');
      final updatedRect = controller.getElementById('rect-1')!;
      expect(updatedRect.boundElements?.map((b) => b.id), contains(textEl.id));
    });
  });
}
