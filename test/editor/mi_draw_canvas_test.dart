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

      // Newly drawn element is auto-selected, so selection overlay stays active.
      expect(
        tester.widgetList(find.byType(CustomPaint)).length,
        baselineCustomPaints + 1,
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

  group('MiDrawCanvas click & multi-select (T2.10)', () {
    testWidgets('click selects topmost element and empty click clears', (
      tester,
    ) async {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 40,
        y: 40,
        width: 120,
        height: 100,
        backgroundColor: '#a5d8ff',
      );
      final ellipse = ExcalidrawEllipseElement(
        id: 'e1',
        x: 80,
        y: 60,
        width: 80,
        height: 80,
        backgroundColor: '#ffc9c9',
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[rect, ellipse]),
      );
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.selection);

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      // Click overlapping region -> selects topmost (ellipse).
      await tester.tapAt(const Offset(120, 100));
      await tester.pump();
      expect(controller.selectedElementIds, <String>{'e1'});

      // Click rectangle-only region (well outside ellipse NW handle) -> selects rect.
      await tester.tapAt(const Offset(45, 45));
      await tester.pump();
      expect(controller.selectedElementIds, <String>{'r1'});

      // Click empty space -> clears selection.
      await tester.tapAt(const Offset(350, 350));
      await tester.pump();
      expect(controller.selectedElementIds, isEmpty);
    });

    testWidgets('Shift+click toggles multi-selection and preserves on empty', (
      tester,
    ) async {
      final r1 = ExcalidrawRectangleElement(
        id: 'r1',
        x: 20,
        y: 20,
        width: 80,
        height: 80,
        backgroundColor: '#b2f2bb',
      );
      final r2 = ExcalidrawRectangleElement(
        id: 'r2',
        x: 150,
        y: 20,
        width: 80,
        height: 80,
        backgroundColor: '#ffec99',
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[r1, r2]),
      );
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.selection);

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      // Select r1 normally.
      await tester.tapAt(const Offset(60, 60));
      await tester.pump();
      expect(controller.selectedElementIds, <String>{'r1'});

      // Hold Shift and click r2 -> both selected.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.tapAt(const Offset(190, 60));
      await tester.pump();
      expect(controller.selectedElementIds, <String>{'r1', 'r2'});

      // Shift+click empty space -> keeps both selected.
      await tester.tapAt(const Offset(350, 350));
      await tester.pump();
      expect(controller.selectedElementIds, <String>{'r1', 'r2'});

      // Shift+click r1 -> toggles r1 off, leaving r2.
      await tester.tapAt(const Offset(60, 60));
      await tester.pump();
      expect(controller.selectedElementIds, <String>{'r2'});
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

      // Re-select both, then tap r1 without Shift -> narrows to r1.
      controller.selectElements(const <String>['r1', 'r2']);
      await tester.pump();
      await tester.tapAt(const Offset(60, 60));
      await tester.pump();
      expect(controller.selectedElementIds, <String>{'r1'});
    });

    test('controller selectAtPoint supports toggle and addToSelection', () {
      final r1 = ExcalidrawRectangleElement(
        id: 'r1',
        x: 0,
        y: 0,
        width: 50,
        height: 50,
        backgroundColor: '#a5d8ff',
      );
      final r2 = ExcalidrawRectangleElement(
        id: 'r2',
        x: 100,
        y: 0,
        width: 50,
        height: 50,
        backgroundColor: '#ffc9c9',
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[r1, r2]),
      );
      addTearDown(controller.dispose);

      expect(controller.selectAtPoint(const Point2D(25, 25))?.id, 'r1');
      expect(controller.selectedElementIds, <String>{'r1'});

      expect(
        controller
            .selectAtPoint(const Point2D(125, 25), addToSelection: true)
            ?.id,
        'r2',
      );
      expect(controller.selectedElementIds, <String>{'r1', 'r2'});

      expect(
        controller.selectAtPoint(const Point2D(25, 25), toggle: true)?.id,
        'r1',
      );
      expect(controller.selectedElementIds, <String>{'r2'});

      expect(controller.selectAtPoint(const Point2D(300, 300)), isNull);
      expect(controller.selectedElementIds, isEmpty);
    });
  });

  group('MiDrawCanvas marquee selection (T2.11)', () {
    testWidgets('dragging from empty space selects intersecting elements', (
      tester,
    ) async {
      final r1 = ExcalidrawRectangleElement(
        id: 'r1',
        x: 50,
        y: 50,
        width: 60,
        height: 60,
        backgroundColor: '#a5d8ff',
      );
      final r2 = ExcalidrawRectangleElement(
        id: 'r2',
        x: 140,
        y: 80,
        width: 60,
        height: 60,
        backgroundColor: '#ffc9c9',
      );
      final r3 = ExcalidrawRectangleElement(
        id: 'r3',
        x: 300,
        y: 300,
        width: 50,
        height: 50,
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[r1, r2, r3]),
      );
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.selection);

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      // Drag marquee box from (20, 20) to (160, 110) -> hits r1 and r2, not r3.
      final drag = await tester.startGesture(
        const Offset(20, 20),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(const Offset(160, 110));
      await tester.pump();
      expect(controller.selectedElementIds, <String>{'r1', 'r2'});

      // Shrink marquee to (20, 20)..(120, 110) before release -> only r1.
      await drag.moveTo(const Offset(120, 110));
      await tester.pump();
      expect(controller.selectedElementIds, <String>{'r1'});

      await drag.up();
      await tester.pump();
      expect(controller.selectedElementIds, <String>{'r1'});
    });

    testWidgets('Shift+marquee merges with existing selection', (tester) async {
      final r1 = ExcalidrawRectangleElement(
        id: 'r1',
        x: 20,
        y: 20,
        width: 50,
        height: 50,
        backgroundColor: '#b2f2bb',
      );
      final r2 = ExcalidrawRectangleElement(
        id: 'r2',
        x: 150,
        y: 150,
        width: 60,
        height: 60,
        backgroundColor: '#ffec99',
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[r1, r2]),
      );
      addTearDown(controller.dispose);
      controller
        ..setTool(MiDrawTool.selection)
        ..selectElement('r1');

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      final drag = await tester.startGesture(
        const Offset(130, 130),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(const Offset(220, 220));
      await tester.pump();
      await drag.up();
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

      expect(controller.selectedElementIds, <String>{'r1', 'r2'});
    });
  });

  group('MiDrawCanvas transform handles (T2.12)', () {
    testWidgets('touching corner and rotation handles grabs handle', (
      tester,
    ) async {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 120,
        height: 80,
        backgroundColor: '#a5d8ff',
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[rect]),
      );
      addTearDown(controller.dispose);
      controller
        ..setTool(MiDrawTool.selection)
        ..selectElement('r1');

      final canvasKey = GlobalKey<MiDrawCanvasState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MiDrawCanvas(key: canvasKey, controller: controller),
          ),
        ),
      );

      // Touch 16px outside SE corner (224, 184) -> within 22px touch radius!
      final touchSe = await tester.startGesture(const Offset(240, 184));
      // Advance past 55ms disambiguation window.
      await tester.pump(const Duration(milliseconds: 70));
      expect(
        canvasKey.currentState!.activeTransformHandle,
        TransformHandleType.se,
      );
      // Selection must remain intact (not cleared or marquee-started).
      expect(controller.selectedElementIds, <String>{'r1'});

      await touchSe.up();
      await tester.pump();
      expect(canvasKey.currentState!.activeTransformHandle, isNull);

      // Touch rotation handle at (160, 96 - 22) = (160, 74).
      final touchRot = await tester.startGesture(const Offset(160, 74));
      await tester.pump(const Duration(milliseconds: 70));
      expect(
        canvasKey.currentState!.activeTransformHandle,
        TransformHandleType.rotation,
      );

      await touchRot.up();
      await tester.pump();
      expect(canvasKey.currentState!.activeTransformHandle, isNull);
    });
  });
}
