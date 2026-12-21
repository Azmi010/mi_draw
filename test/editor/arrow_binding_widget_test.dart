import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('Arrow binding widget integration (T3.01)', () {
    testWidgets('drawing an arrow between two rectangles binds both ends', (
      tester,
    ) async {
      final rectA = ExcalidrawRectangleElement(
        id: 'rect-a',
        x: 100,
        y: 100,
        width: 100,
        height: 80,
      );
      final rectB = ExcalidrawRectangleElement(
        id: 'rect-b',
        x: 300,
        y: 100,
        width: 100,
        height: 80,
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[rectA, rectB]),
      )..setTool(MiDrawTool.arrow);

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

      // Drag from rectA right edge (205, 140) to rectB left edge (295, 140).
      final gesture = await tester.startGesture(
        const Offset(205, 140),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await gesture.moveTo(const Offset(295, 140));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      final arrows = controller.scene.elements
          .whereType<ExcalidrawArrowElement>()
          .toList();
      expect(arrows.length, 1);
      final arrow = arrows.first;
      expect(arrow.startBinding?.elementId, 'rect-a');
      expect(arrow.endBinding?.elementId, 'rect-b');
      expect(arrow.startBinding?.gap, closeTo(5.0, 1e-6));
      expect(arrow.endBinding?.gap, closeTo(5.0, 1e-6));

      final updatedA = controller.getElementById('rect-a')!;
      final updatedB = controller.getElementById('rect-b')!;
      expect(updatedA.boundElements?.map((b) => b.id), contains(arrow.id));
      expect(updatedB.boundElements?.map((b) => b.id), contains(arrow.id));

      // Undo reverts both the arrow (soft-deleted) and target boundElements atomically.
      expect(controller.undo(), isTrue);
      expect(
        controller.scene.elements.whereType<ExcalidrawArrowElement>().where(
          (e) => !e.isDeleted,
        ),
        isEmpty,
      );
      expect(
        controller.getElementById('rect-a')!.boundElements ?? const [],
        isEmpty,
      );
      expect(
        controller.getElementById('rect-b')!.boundElements ?? const [],
        isEmpty,
      );
    });

    testWidgets(
      '2-point arrow drawn across a single shape only binds start end',
      (tester) async {
        final rect = ExcalidrawRectangleElement(
          id: 'rect-1',
          x: 100,
          y: 100,
          width: 120,
          height: 120,
          backgroundColor: '#ffcccc',
        );
        final controller = MiDrawController(
          initialScene: Scene(elements: <ExcalidrawElement>[rect]),
        )..setTool(MiDrawTool.arrow);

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

        final gesture = await tester.startGesture(
          const Offset(120, 160),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump();
        await gesture.moveTo(const Offset(200, 160));
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        final arrow = controller.scene.elements
            .whereType<ExcalidrawArrowElement>()
            .single;
        expect(arrow.startBinding?.elementId, 'rect-1');
        expect(arrow.endBinding, isNull);
      },
    );

    testWidgets(
      'moving a bound rectangle updates attached arrow and undo restores both',
      (tester) async {
        final rectA = ExcalidrawRectangleElement(
          id: 'rect-a',
          x: 100,
          y: 100,
          width: 100,
          height: 80,
        );
        final rectB = ExcalidrawRectangleElement(
          id: 'rect-b',
          x: 300,
          y: 100,
          width: 100,
          height: 80,
        );
        final controller = MiDrawController(
          initialScene: Scene(elements: <ExcalidrawElement>[rectA, rectB]),
        );
        final arrow = controller.addArrowWithBindings(
          ExcalidrawArrowElement(
            id: 'arr-1',
            x: 205,
            y: 140,
            width: 90,
            points: const <Point2D>[Point2D(0, 0), Point2D(90, 0)],
          ),
        );
        final initialEndX = arrow.x + arrow.points.last.x;

        // Move rect-b right by 60px and down by 40px.
        controller.moveElements(<String>['rect-b'], dx: 60, dy: 40);
        final movedArrow =
            controller.getElementById('arr-1')! as ExcalidrawArrowElement;
        final movedEndX = movedArrow.x + movedArrow.points.last.x;
        final movedEndY = movedArrow.y + movedArrow.points.last.y;
        expect(movedEndX, greaterThan(initialEndX + 40));
        expect(movedEndY, greaterThan(145));

        // Undo reverts both rect-b and arr-1 atomically in one step.
        expect(controller.undo(), isTrue);
        final undoneB = controller.getElementById('rect-b')!;
        final undoneArrow =
            controller.getElementById('arr-1')! as ExcalidrawArrowElement;
        expect(undoneB.x, 300);
        expect(undoneB.y, 100);
        expect(undoneArrow.x + undoneArrow.points.last.x, closeTo(295, 1e-6));
      },
    );

    testWidgets(
      'duplicating and deleting bound elements leaves no dangling refs',
      (tester) async {
        final rectA = ExcalidrawRectangleElement(
          id: 'rect-a',
          x: 100,
          y: 100,
          width: 100,
          height: 80,
        );
        final rectB = ExcalidrawRectangleElement(
          id: 'rect-b',
          x: 300,
          y: 100,
          width: 100,
          height: 80,
        );
        final controller =
            MiDrawController(
              initialScene: Scene(elements: <ExcalidrawElement>[rectA, rectB]),
            )..addArrowWithBindings(
              ExcalidrawArrowElement(
                id: 'arr-1',
                x: 205,
                y: 140,
                width: 90,
                points: const <Point2D>[Point2D(0, 0), Point2D(90, 0)],
              ),
            );

        // Duplicate all three together -> internal bindings remapped.
        final copies = controller.duplicateElements(<String>[
          'rect-a',
          'rect-b',
          'arr-1',
        ]);
        expect(copies.length, 3);
        final copyA = copies[0];
        final copyB = copies[1];
        final copyArrow = copies[2] as ExcalidrawArrowElement;
        expect(copyArrow.startBinding?.elementId, copyA.id);
        expect(copyArrow.endBinding?.elementId, copyB.id);
        expect(copyA.boundElements?.map((b) => b.id), contains(copyArrow.id));
        expect(copyB.boundElements?.map((b) => b.id), contains(copyArrow.id));

        // Delete original rect-a -> original arr-1 startBinding cleared.
        controller.deleteElements(<String>['rect-a']);
        final origArrow =
            controller.getElementById('arr-1')! as ExcalidrawArrowElement;
        expect(origArrow.startBinding, isNull);
        expect(origArrow.endBinding?.elementId, 'rect-b');
        // Duplicated arrow is untouched.
        final freshCopyArrow =
            controller.getElementById(copyArrow.id)! as ExcalidrawArrowElement;
        expect(freshCopyArrow.startBinding?.elementId, copyA.id);
      },
    );
  });
}
