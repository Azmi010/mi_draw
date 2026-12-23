import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  Future<MiDrawController> pumpCanvas(
    WidgetTester tester,
    List<ExcalidrawElement> elements,
  ) async {
    final controller = MiDrawController(initialScene: Scene(elements: elements))
      ..setTool(MiDrawTool.eraser);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 600,
            height: 400,
            child: MiDrawCanvas(controller: controller),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('erases elements crossed by mouse drag in one undo step', (
    tester,
  ) async {
    final r1 = ExcalidrawRectangleElement(
      id: 'r1',
      x: 50,
      y: 100,
      width: 60,
      height: 60,
      backgroundColor: '#a5d8ff',
    );
    final r2 = ExcalidrawRectangleElement(
      id: 'r2',
      x: 160,
      y: 100,
      width: 60,
      height: 60,
      backgroundColor: '#ffec99',
    );
    final untouched = ExcalidrawRectangleElement(
      id: 'keep',
      x: 350,
      y: 250,
      width: 60,
      height: 60,
      backgroundColor: '#b2f2bb',
    );
    final controller = await pumpCanvas(tester, <ExcalidrawElement>[
      r1,
      r2,
      untouched,
    ]);

    final gesture = await tester.startGesture(
      const Offset(20, 130),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveTo(const Offset(260, 130));
    await tester.pump();
    // Elements are only queued while dragging (not yet deleted).
    expect(controller.scene.activeElements, hasLength(3));

    await gesture.up();
    await tester.pumpAndSettle();

    expect(controller.scene.activeElements.map((e) => e.id).toList(), <String>[
      'keep',
    ]);
    // Eraser stays active after erasing.
    expect(controller.activeTool, MiDrawTool.eraser);

    // Entire stroke undoes in a single step.
    expect(controller.undo(), isTrue);
    expect(controller.scene.activeElements, hasLength(3));
  });

  testWidgets('works with touch input and skips locked elements', (
    tester,
  ) async {
    final unlocked = ExcalidrawRectangleElement(
      id: 'u1',
      x: 80,
      y: 100,
      width: 60,
      height: 60,
      backgroundColor: '#ffc9c9',
    );
    final locked = ExcalidrawRectangleElement(
      id: 'l1',
      x: 180,
      y: 100,
      width: 60,
      height: 60,
      backgroundColor: '#d0bfff',
      locked: true,
    );
    final controller = await pumpCanvas(tester, <ExcalidrawElement>[
      unlocked,
      locked,
    ]);

    final gesture = await tester.startGesture(const Offset(60, 130));
    await tester.pump(const Duration(milliseconds: 60));
    await gesture.moveTo(const Offset(260, 130));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(controller.scene.activeElements.map((e) => e.id).toList(), <String>[
      'l1',
    ]);
  });

  testWidgets('erasing a container also removes its bound text label', (
    tester,
  ) async {
    final rect = ExcalidrawRectangleElement(
      id: 'box',
      x: 100,
      y: 100,
      width: 120,
      height: 80,
      backgroundColor: '#a5d8ff',
      boundElements: <BoundElement>[BoundElement(id: 'label', type: 'text')],
    );
    final label = ExcalidrawTextElement(
      id: 'label',
      x: 130,
      y: 130,
      width: 60,
      height: 24,
      text: 'Halo',
      originalText: 'Halo',
      containerId: 'box',
    );
    final controller = await pumpCanvas(tester, <ExcalidrawElement>[
      rect,
      label,
    ]);

    final gesture = await tester.startGesture(
      const Offset(115, 115),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.up();
    await tester.pumpAndSettle();

    expect(controller.scene.activeElements, isEmpty);
  });

  testWidgets('pinch cancel aborts erasing without deleting elements', (
    tester,
  ) async {
    final rect = ExcalidrawRectangleElement(
      id: 'r1',
      x: 100,
      y: 100,
      width: 80,
      height: 80,
      backgroundColor: '#a5d8ff',
    );
    final controller = await pumpCanvas(tester, <ExcalidrawElement>[rect]);

    final g1 = await tester.startGesture(const Offset(120, 120));
    await tester.pump(const Duration(milliseconds: 60));
    // Add second finger to trigger pinch/cancel mid-erase.
    final g2 = await tester.startGesture(const Offset(300, 300));
    await g2.moveBy(const Offset(20, 20));
    await tester.pump();
    await g1.up();
    await g2.up();
    await tester.pumpAndSettle();

    expect(controller.scene.activeElements, hasLength(1));
  });
}
