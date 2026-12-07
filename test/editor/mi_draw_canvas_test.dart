import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

Widget _buildCanvasApp({
  required MiDrawController controller,
  int Function()? clock,
  math.Random? random,
}) => MaterialApp(
  home: Scaffold(
    body: SizedBox(
      width: 500,
      height: 400,
      child: MiDrawCanvas(
        controller: controller,
        clock: clock,
        random: random,
        autofocus: true,
      ),
    ),
  ),
);

void main() {
  group('MiDrawCanvas shape tools (T2.04)', () {
    testWidgets('draws rectangle, ellipse, and diamond with live preview', (
      tester,
    ) async {
      final controller = MiDrawController(random: math.Random(10));
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _buildCanvasApp(controller: controller, random: math.Random(20)),
      );

      // 1. Rectangle (unlocked -> returns to selection after draw)
      controller.setTool(MiDrawTool.rectangle);
      await tester.pump();

      final baselineCustomPaints = tester
          .widgetList(find.byType(CustomPaint))
          .length;

      final rectDrag = await tester.startGesture(
        const Offset(50, 60),
        kind: PointerDeviceKind.mouse,
      );
      await rectDrag.moveTo(const Offset(170, 140));
      await tester.pump();

      // Interactive preview layer adds a CustomPaint during drag.
      expect(
        tester.widgetList(find.byType(CustomPaint)).length,
        baselineCustomPaints + 1,
      );
      expect(controller.scene.activeElements, isEmpty);

      await rectDrag.up();
      await tester.pump();

      expect(
        tester.widgetList(find.byType(CustomPaint)).length,
        baselineCustomPaints,
      );
      expect(controller.scene.activeElements, hasLength(1));
      final rect = controller.scene.activeElements.first;
      expect(rect, isA<ExcalidrawRectangleElement>());
      expect(rect.x, 50);
      expect(rect.y, 60);
      expect(rect.width, 120);
      expect(rect.height, 80);
      expect(controller.activeTool, MiDrawTool.selection);
      expect(controller.isSelected(rect.id), isTrue);

      // 2. Ellipse with locked tool (stays on ellipse)
      controller.setTool(MiDrawTool.ellipse, locked: true);
      await tester.pump();

      final ellipseDrag = await tester.startGesture(
        const Offset(300, 200),
        kind: PointerDeviceKind.mouse,
      );
      await ellipseDrag.moveTo(const Offset(220, 140));
      await ellipseDrag.up();
      await tester.pump();

      expect(controller.scene.activeElements, hasLength(2));
      final ellipse = controller.scene.activeElements[1];
      expect(ellipse, isA<ExcalidrawEllipseElement>());
      expect(ellipse.x, 220);
      expect(ellipse.y, 140);
      expect(ellipse.width, 80);
      expect(ellipse.height, 60);
      expect(controller.activeTool, MiDrawTool.ellipse);

      // 3. Diamond via touch (waits for 55ms disambiguation)
      controller.setTool(MiDrawTool.diamond, locked: false);
      await tester.pump();

      final diamondDrag = await tester.startGesture(const Offset(100, 250));
      await tester.pump(const Duration(milliseconds: 60));
      await diamondDrag.moveTo(const Offset(190, 330));
      await diamondDrag.up();
      await tester.pump();

      expect(controller.scene.activeElements, hasLength(3));
      expect(
        controller.scene.activeElements[2],
        isA<ExcalidrawDiamondElement>(),
      );
      expect(controller.activeTool, MiDrawTool.selection);
    });

    testWidgets('respects viewport pan/zoom and ignores micro-taps', (
      tester,
    ) async {
      final controller = MiDrawController(
        initialViewport: const SceneViewport(scrollX: 50, scrollY: 20, zoom: 2),
        random: math.Random(30),
      );
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.rectangle);

      await tester.pumpWidget(
        _buildCanvasApp(controller: controller, random: math.Random(40)),
      );

      // Micro-tap (< 2px) should not add an element.
      final tap = await tester.startGesture(
        const Offset(100, 100),
        kind: PointerDeviceKind.mouse,
      );
      await tap.up();
      await tester.pump();
      expect(controller.scene.activeElements, isEmpty);

      // Screen (100, 40) -> scene: (100/2 - 50, 40/2 - 20) = (0, 0)
      // Screen (200, 120) -> scene: (200/2 - 50, 120/2 - 20) = (50, 40)
      final drag = await tester.startGesture(
        const Offset(100, 40),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(const Offset(200, 120));
      await drag.up();
      await tester.pump();

      expect(controller.scene.activeElements, hasLength(1));
      final el = controller.scene.activeElements.first;
      expect(el.x, closeTo(0, 1e-6));
      expect(el.y, closeTo(0, 1e-6));
      expect(el.width, closeTo(50, 1e-6));
      expect(el.height, closeTo(40, 1e-6));
    });

    testWidgets('pinch cancels active drawing preview without adding element', (
      tester,
    ) async {
      final controller = MiDrawController(random: math.Random(50));
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.rectangle);

      await tester.pumpWidget(
        _buildCanvasApp(controller: controller, random: math.Random(60)),
      );

      final f1 = await tester.startGesture(const Offset(150, 150), pointer: 1);
      await tester.pump(const Duration(milliseconds: 60));
      await f1.moveBy(const Offset(30, 30));
      await tester.pump();

      // Second finger triggers pinchZoomPan -> cancels active shape preview.
      final f2 = await tester.startGesture(const Offset(250, 150), pointer: 2);
      await f1.moveBy(const Offset(-20, 0));
      await f2.moveBy(const Offset(20, 0));
      await f1.up();
      await f2.up();
      await tester.pump();

      expect(controller.scene.activeElements, isEmpty);
      expect(controller.viewport.zoom, greaterThan(1.0));
    });

    testWidgets('Shift constrains square and Alt expands from center', (
      tester,
    ) async {
      final controller = MiDrawController(random: math.Random(70));
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.rectangle);

      await tester.pumpWidget(
        _buildCanvasApp(controller: controller, random: math.Random(80)),
      );

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);

      final drag = await tester.startGesture(
        const Offset(200, 200),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(const Offset(240, 220));
      await drag.up();
      await tester.pump();

      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

      expect(controller.scene.activeElements, hasLength(1));
      final el = controller.scene.activeElements.first;
      expect(el.x, 160);
      expect(el.y, 160);
      expect(el.width, 80);
      expect(el.height, 80);
    });

    testWidgets('draws 2-point arrow by drag and multi-point line by taps', (
      tester,
    ) async {
      final canvasKey = GlobalKey<MiDrawCanvasState>();
      final controller = MiDrawController(random: math.Random(90));
      addTearDown(controller.dispose);
      int? lastMultiPointCount;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 500,
              height: 400,
              child: MiDrawCanvas(
                key: canvasKey,
                controller: controller,
                random: math.Random(91),
                autofocus: true,
                onMultiPointChanged: (count) => lastMultiPointCount = count,
              ),
            ),
          ),
        ),
      );

      // 1. 2-point drag with Arrow tool.
      controller.setTool(MiDrawTool.arrow);
      await tester.pump();

      final arrowDrag = await tester.startGesture(
        const Offset(40, 40),
        kind: PointerDeviceKind.mouse,
      );
      await arrowDrag.moveTo(const Offset(160, 100));
      await arrowDrag.up();
      await tester.pump();

      expect(controller.scene.activeElements, hasLength(1));
      final arrow =
          controller.scene.activeElements.first as ExcalidrawArrowElement;
      expect(arrow.points, const <Point2D>[Point2D(0, 0), Point2D(120, 60)]);
      expect(arrow.endArrowhead, Arrowhead.arrow);
      expect(controller.activeTool, MiDrawTool.selection);

      // 2. Multi-point Line by taps, completed via Enter key.
      controller.setTool(MiDrawTool.line);
      await tester.pump();

      final p1 = await tester.startGesture(
        const Offset(100, 200),
        kind: PointerDeviceKind.mouse,
      );
      await p1.up();
      await tester.pump();
      expect(lastMultiPointCount, 1);
      expect(canvasKey.currentState!.isMultiPointDrawing, isTrue);

      final p2 = await tester.startGesture(
        const Offset(200, 200),
        kind: PointerDeviceKind.mouse,
      );
      await p2.up();
      await tester.pump();
      expect(lastMultiPointCount, 2);

      final p3 = await tester.startGesture(
        const Offset(200, 280),
        kind: PointerDeviceKind.mouse,
      );
      await p3.up();
      await tester.pump();
      expect(lastMultiPointCount, 3);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(lastMultiPointCount, isNull);
      expect(canvasKey.currentState!.isMultiPointDrawing, isFalse);
      expect(controller.scene.activeElements, hasLength(2));
      final line = controller.scene.activeElements[1] as ExcalidrawLineElement;
      expect(line.points, const <Point2D>[
        Point2D(0, 0),
        Point2D(100, 0),
        Point2D(100, 80),
      ]);
      expect(controller.activeTool, MiDrawTool.selection);
    });

    testWidgets('completes multi-point line via double-tap', (tester) async {
      var nowMs = 1000;
      final controller = MiDrawController(random: math.Random(95));
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.line);

      await tester.pumpWidget(
        _buildCanvasApp(
          controller: controller,
          clock: () => nowMs,
          random: math.Random(96),
        ),
      );

      final p1 = await tester.startGesture(
        const Offset(60, 60),
        kind: PointerDeviceKind.mouse,
      );
      await p1.up();
      await tester.pump();

      nowMs += 400; // Outside double-tap window so p2 is a new vertex.
      final p2 = await tester.startGesture(
        const Offset(160, 60),
        kind: PointerDeviceKind.mouse,
      );
      await p2.up();
      await tester.pump();

      nowMs += 120; // Within 300ms double-tap window -> finishes line.
      final p3 = await tester.startGesture(
        const Offset(160, 60),
        kind: PointerDeviceKind.mouse,
      );
      await p3.up();
      await tester.pump();

      expect(controller.scene.activeElements, hasLength(1));
      final line =
          controller.scene.activeElements.first as ExcalidrawLineElement;
      expect(line.points, const <Point2D>[Point2D(0, 0), Point2D(100, 0)]);
    });

    testWidgets(
      'draws freedraw with stylus pressure and stays in freedraw tool',
      (tester) async {
        final controller = MiDrawController(random: math.Random(100));
        addTearDown(controller.dispose);
        controller.setTool(MiDrawTool.freedraw);

        await tester.pumpWidget(
          _buildCanvasApp(controller: controller, random: math.Random(101)),
        );

        // Stylus stroke with varying pressure.
        tester.binding.handlePointerEvent(
          const PointerDownEvent(
            pointer: 30,
            kind: PointerDeviceKind.stylus,
            position: Offset(50, 50),
            pressure: 0.3,
            pressureMin: 0,
          ),
        );
        tester.binding.handlePointerEvent(
          const PointerMoveEvent(
            pointer: 30,
            kind: PointerDeviceKind.stylus,
            position: Offset(90, 70),
            delta: Offset(40, 20),
            pressure: 0.7,
            pressureMin: 0,
          ),
        );
        tester.binding.handlePointerEvent(
          const PointerMoveEvent(
            pointer: 30,
            kind: PointerDeviceKind.stylus,
            position: Offset(130, 80),
            delta: Offset(40, 10),
            pressure: 0.9,
            pressureMin: 0,
          ),
        );
        tester.binding.handlePointerEvent(
          const PointerUpEvent(
            pointer: 30,
            kind: PointerDeviceKind.stylus,
            position: Offset(130, 80),
          ),
        );
        await tester.pump();

        expect(controller.scene.activeElements, hasLength(1));
        final stroke1 =
            controller.scene.activeElements.first as ExcalidrawFreedrawElement;
        expect(stroke1.simulatePressure, isFalse);
        expect(stroke1.pressures, <double>[0.3, 0.7, 0.9]);
        expect(stroke1.lastCommittedPoint, isNotNull);
        expect(controller.activeTool, MiDrawTool.freedraw);

        // Mouse stroke uses simulated pressure.
        final mouse = await tester.startGesture(
          const Offset(200, 100),
          kind: PointerDeviceKind.mouse,
        );
        await mouse.moveTo(const Offset(250, 130));
        await mouse.up();
        await tester.pump();

        expect(controller.scene.activeElements, hasLength(2));
        final stroke2 =
            controller.scene.activeElements[1] as ExcalidrawFreedrawElement;
        expect(stroke2.simulatePressure, isTrue);
        expect(stroke2.pressures, isEmpty);
        expect(controller.activeTool, MiDrawTool.freedraw);
      },
    );
  });
}
