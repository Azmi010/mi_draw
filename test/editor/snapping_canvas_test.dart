import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  Future<MiDrawController> pumpCanvas(WidgetTester tester) async {
    final controller = MiDrawController(
      initialScene: Scene(
        elements: <ExcalidrawElement>[
          ExcalidrawRectangleElement(
            id: 'ref',
            x: 100,
            y: 40,
            width: 80,
            height: 60,
            backgroundColor: '#a5d8ff',
          ),
          ExcalidrawRectangleElement(
            id: 'moving',
            x: 104,
            y: 180,
            width: 80,
            height: 60,
            backgroundColor: '#ffec99',
          ),
        ],
      ),
    );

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

  testWidgets('dragging element snaps its left edge to nearby reference', (
    tester,
  ) async {
    final controller = await pumpCanvas(tester);
    controller.selectElements(<String>{'moving'});
    await tester.pump();

    final gesture = await tester.startGesture(
      const Offset(144, 210),
      kind: PointerDeviceKind.mouse,
    );
    // Drag down-right slightly: raw X becomes 105 (within 8 px of ref.x = 100).
    await gesture.moveTo(const Offset(145, 225));
    await tester.pump();

    final moved = controller.getElementById('moving')!;
    expect(moved.x, closeTo(100, 1e-6));
    expect(moved.y, closeTo(195, 1e-6));

    await gesture.up();
    await tester.pumpAndSettle();

    final afterUp = controller.getElementById('moving')!;
    expect(afterUp.x, closeTo(100, 1e-6));
  });

  testWidgets('dragging does not snap when objectsSnapModeEnabled is false', (
    tester,
  ) async {
    final controller = await pumpCanvas(tester);
    controller
      ..setObjectsSnapMode(enabled: false)
      ..selectElements(<String>{'moving'});
    await tester.pump();

    final gesture = await tester.startGesture(
      const Offset(144, 210),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveTo(const Offset(145, 225));
    await tester.pump();

    final moved = controller.getElementById('moving')!;
    expect(moved.x, closeTo(105, 1e-6));
    expect(moved.y, closeTo(195, 1e-6));

    await gesture.up();
    await tester.pumpAndSettle();
  });

  test('controller toggleObjectsSnapMode toggles editor state', () {
    final controller = MiDrawController();
    expect(controller.objectsSnapModeEnabled, isTrue);
    expect(controller.toggleObjectsSnapMode(), isFalse);
    expect(controller.objectsSnapModeEnabled, isFalse);
    controller.setObjectsSnapMode(enabled: true);
    expect(controller.objectsSnapModeEnabled, isTrue);
  });

  testWidgets('dragging element snaps to grid when gridModeEnabled is true', (
    tester,
  ) async {
    final controller = await pumpCanvas(tester);
    controller
      ..setGridSize(20)
      ..setGridModeEnabled(enabled: true)
      ..selectElements(<String>{'moving'});
    await tester.pump();

    final gesture = await tester.startGesture(
      const Offset(144, 210),
      kind: PointerDeviceKind.mouse,
    );
    // Raw position becomes (104 + 9, 180 + 13) = (113, 193) -> snaps to (120, 200).
    await gesture.moveTo(const Offset(153, 223));
    await tester.pump();

    final moved = controller.getElementById('moving')!;
    expect(moved.x, closeTo(120, 1e-6));
    expect(moved.y, closeTo(200, 1e-6));

    await gesture.up();
    await tester.pumpAndSettle();
  });

  test('controller toggleGridMode toggles appState.gridModeEnabled', () {
    final controller = MiDrawController();
    expect(controller.appState.gridModeEnabled, isFalse);
    expect(controller.toggleGridMode(), isTrue);
    expect(controller.appState.gridModeEnabled, isTrue);
    expect(controller.toggleGridMode(), isFalse);
    expect(controller.appState.gridModeEnabled, isFalse);
  });
}
