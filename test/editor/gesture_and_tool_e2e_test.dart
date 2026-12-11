import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('Gesture and tool end-to-end widget tests (T2.31)', () {
    testWidgets('hand tool pans viewport and mouse wheel zooms', (
      tester,
    ) async {
      final controller = MiDrawController()..setTool(MiDrawTool.hand);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: MiDrawCanvas(controller: controller),
            ),
          ),
        ),
      );
      await tester.pump();

      final initialX = controller.viewport.scrollX;
      final initialY = controller.viewport.scrollY;

      await tester.drag(find.byType(MiDrawCanvas), const Offset(80, 50));
      await tester.pump();

      expect(controller.viewport.scrollX, closeTo(initialX + 80, 1.0));
      expect(controller.viewport.scrollY, closeTo(initialY + 50, 1.0));

      // Mouse wheel with Ctrl zooms in.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(const Offset(400, 300)));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -120)));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(controller.viewport.zoom, greaterThan(1.0));
    });

    testWidgets('tool lock keeps drawing tool active across multiple shapes', (
      tester,
    ) async {
      final controller = MiDrawController()
        ..setTool(MiDrawTool.ellipse)
        ..setToolLocked(locked: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: MiDrawCanvas(controller: controller),
            ),
          ),
        ),
      );
      await tester.pump();

      // Draw first ellipse.
      final g1 = await tester.startGesture(
        const Offset(100, 100),
        kind: PointerDeviceKind.mouse,
      );
      await g1.moveTo(const Offset(180, 160));
      await tester.pump();
      await g1.up();
      await tester.pump();

      expect(controller.scene.activeElements.length, 1);
      expect(controller.activeTool, MiDrawTool.ellipse);

      // Draw second ellipse without re-selecting tool.
      final g2 = await tester.startGesture(
        const Offset(250, 100),
        kind: PointerDeviceKind.mouse,
      );
      await g2.moveTo(const Offset(330, 160));
      await tester.pump();
      await g2.up();
      await tester.pump();

      expect(controller.scene.activeElements.length, 2);
      expect(controller.activeTool, MiDrawTool.ellipse);
    });

    testWidgets('Escape cancels active multi-point line drawing', (
      tester,
    ) async {
      final controller = MiDrawController()..setTool(MiDrawTool.line);
      final multiPointCounts = <int?>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: MiDrawCanvas(
                controller: controller,
                autofocus: true,
                onMultiPointChanged: multiPointCounts.add,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tapAt(const Offset(120, 150));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tapAt(const Offset(220, 150));
      await tester.pump(const Duration(milliseconds: 60));

      expect(multiPointCounts, contains(2));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      expect(controller.scene.activeElements, isEmpty);
      expect(multiPointCounts.last, isNull);
    });

    testWidgets(
      'integrated MiDrawConfig toolbar + canvas draw, duplicate, and undo',
      (tester) async {
        final controller = MiDrawController();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: MiDrawCanvas(
                  controller: controller,
                  config: const MiDrawConfig(showZoomControls: true),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // Select rectangle tool from built-in toolbar.
        await tester.tap(find.byTooltip('Rectangle'));
        await tester.pump();
        expect(controller.activeTool, MiDrawTool.rectangle);

        // Draw rectangle on canvas.
        final g = await tester.startGesture(const Offset(150, 150));
        await tester.pump(const Duration(milliseconds: 60));
        await g.moveTo(const Offset(260, 230));
        await tester.pump();
        await g.up();
        await tester.pump();

        expect(controller.scene.activeElements.length, 1);
        expect(controller.hasSelection, isTrue);

        // Duplicate from contextual toolbar button.
        await tester.tap(find.byTooltip('Duplicate'));
        await tester.pump();
        expect(controller.scene.activeElements.length, 2);

        // Undo duplicate from toolbar button.
        await tester.tap(find.byTooltip('Undo'));
        await tester.pump();
        expect(controller.scene.activeElements.length, 1);
      },
    );
  });
}
