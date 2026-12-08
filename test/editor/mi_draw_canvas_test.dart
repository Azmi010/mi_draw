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

  group('MiDrawCanvas move (T2.13)', () {
    testWidgets('drags single unselected element and bumps version on end', (
      tester,
    ) async {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 50,
        y: 60,
        width: 100,
        height: 80,
        backgroundColor: '#a5d8ff',
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[rect]),
        random: math.Random(1),
        clock: () => 5000,
      );
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.selection);

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      final drag = await tester.startGesture(
        const Offset(100, 100),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(const Offset(145, 130));
      await tester.pump();

      expect(controller.selectedElementIds, <String>{'r1'});
      final during = controller.getElementById('r1')!;
      expect(during.x, closeTo(95, 1e-6));
      expect(during.y, closeTo(90, 1e-6));
      expect(during.version, 1);

      await drag.up();
      await tester.pump();

      final committed = controller.getElementById('r1')!;
      expect(committed.x, closeTo(95, 1e-6));
      expect(committed.y, closeTo(90, 1e-6));
      expect(committed.version, 2);
      expect(committed.updated, 5000);
    });

    testWidgets('moves multi-selection together and skips locked elements', (
      tester,
    ) async {
      final r1 = ExcalidrawRectangleElement(
        id: 'r1',
        x: 40,
        y: 40,
        width: 60,
        height: 60,
        backgroundColor: '#a5d8ff',
      );
      final r2 = ExcalidrawEllipseElement(
        id: 'r2',
        x: 140,
        y: 60,
        width: 60,
        height: 60,
        backgroundColor: '#ffc9c9',
      );
      final rLocked = ExcalidrawRectangleElement(
        id: 'locked',
        x: 240,
        y: 40,
        width: 50,
        height: 50,
        backgroundColor: '#d0bfff',
        locked: true,
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[r1, r2, rLocked]),
      );
      addTearDown(controller.dispose);
      controller
        ..setTool(MiDrawTool.selection)
        ..selectElements(const <String>['r1', 'r2', 'locked']);

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      // Drag on r1 -> r1 and r2 move, locked stays, multi-selection preserved.
      final drag = await tester.startGesture(
        const Offset(70, 70),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(const Offset(120, 100));
      await drag.up();
      await tester.pump();

      expect(controller.selectedElementIds, <String>{'r1', 'r2', 'locked'});
      expect(controller.getElementById('r1')!.x, closeTo(90, 1e-6));
      expect(controller.getElementById('r1')!.y, closeTo(70, 1e-6));
      expect(controller.getElementById('r1')!.version, 2);
      expect(controller.getElementById('r2')!.x, closeTo(190, 1e-6));
      expect(controller.getElementById('r2')!.y, closeTo(90, 1e-6));
      expect(controller.getElementById('r2')!.version, 2);
      expect(controller.getElementById('locked')!.x, 240);
      expect(controller.getElementById('locked')!.y, 40);
      expect(controller.getElementById('locked')!.version, 1);
    });

    testWidgets(
      'respects 4px screen drag threshold and narrows multi-select on micro-drag',
      (tester) async {
        final r1 = ExcalidrawRectangleElement(
          id: 'r1',
          x: 40,
          y: 40,
          width: 60,
          height: 60,
          backgroundColor: '#a5d8ff',
        );
        final r2 = ExcalidrawRectangleElement(
          id: 'r2',
          x: 140,
          y: 40,
          width: 60,
          height: 60,
          backgroundColor: '#ffc9c9',
        );
        final controller = MiDrawController(
          initialScene: Scene(elements: <ExcalidrawElement>[r1, r2]),
        );
        addTearDown(controller.dispose);
        controller
          ..setTool(MiDrawTool.selection)
          ..selectElements(const <String>['r1', 'r2']);

        await tester.pumpWidget(_buildCanvasApp(controller: controller));

        // Move 3px (<= 4px threshold) -> should NOT move, should narrow to r1.
        final microDrag = await tester.startGesture(
          const Offset(70, 70),
          kind: PointerDeviceKind.mouse,
        );
        await microDrag.moveTo(const Offset(73, 70));
        await tester.pump();

        expect(controller.getElementById('r1')!.x, 40);
        expect(controller.getElementById('r2')!.x, 140);

        await microDrag.up();
        await tester.pump();

        expect(controller.selectedElementIds, <String>{'r1'});
        expect(controller.getElementById('r1')!.x, 40);
        expect(controller.getElementById('r1')!.version, 1);
      },
    );

    testWidgets('drag threshold scales with viewport zoom', (tester) async {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 50,
        y: 50,
        width: 80,
        height: 80,
        backgroundColor: '#b2f2bb',
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[rect]),
        initialViewport: const SceneViewport(zoom: 2),
      );
      addTearDown(controller.dispose);
      controller
        ..setTool(MiDrawTool.selection)
        ..selectElement('r1');

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      // At zoom 2.0, scene (90, 90) is at screen (180, 180).
      // Move 6 screen px (3 scene px) -> exceeds 4 screen px threshold!
      final drag = await tester.startGesture(
        const Offset(180, 180),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(const Offset(186, 180));
      await drag.up();
      await tester.pump();

      expect(controller.getElementById('r1')!.x, closeTo(53, 1e-6));
      expect(controller.getElementById('r1')!.version, 2);
    });

    testWidgets('pinch mid-drag cancels move and restores initial position', (
      tester,
    ) async {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 100,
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

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      final f1 = await tester.startGesture(const Offset(150, 140), pointer: 1);
      await tester.pump(const Duration(milliseconds: 70));
      await f1.moveTo(const Offset(190, 170));
      await tester.pump();

      expect(controller.getElementById('r1')!.x, closeTo(140, 1e-6));

      // Second finger triggers pinchZoomPan -> cancels move and restores (100, 100).
      final f2 = await tester.startGesture(const Offset(260, 140), pointer: 2);
      await f1.moveBy(const Offset(-15, 0));
      await f2.moveBy(const Offset(15, 0));
      await f1.up();
      await f2.up();
      await tester.pump();

      expect(controller.getElementById('r1')!.x, 100);
      expect(controller.getElementById('r1')!.y, 100);
      expect(controller.getElementById('r1')!.version, 1);
    });
  });

  group('MiDrawCanvas shape resize (T2.14)', () {
    testWidgets('drags SE handle to resize shape and bumps version on end', (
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
        clock: () => 7000,
      );
      addTearDown(controller.dispose);
      controller
        ..setTool(MiDrawTool.selection)
        ..selectElement('r1');

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      // SE handle is at (224, 184) (with 4px padding at zoom 1).
      final drag = await tester.startGesture(
        const Offset(224, 184),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(const Offset(264, 214));
      await tester.pump();

      final during = controller.getElementById('r1')!;
      expect(during.width, closeTo(160, 1e-6));
      expect(during.height, closeTo(110, 1e-6));
      expect(during.version, 1);

      await drag.up();
      await tester.pump();

      final committed = controller.getElementById('r1')!;
      expect(committed.width, closeTo(160, 1e-6));
      expect(committed.height, closeTo(110, 1e-6));
      expect(committed.version, 2);
      expect(committed.updated, 7000);
    });

    testWidgets('Shift constrains aspect ratio and Alt resizes from center', (
      tester,
    ) async {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 120,
        height: 60,
        backgroundColor: '#ffc9c9',
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[rect]),
      );
      addTearDown(controller.dispose);
      controller
        ..setTool(MiDrawTool.selection)
        ..selectElement('r1');

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);

      final drag = await tester.startGesture(
        const Offset(224, 164),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(const Offset(254, 174));
      await drag.up();
      await tester.pump();

      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

      final resized = controller.getElementById('r1')!;
      // Center stays at (160, 130); 2:1 aspect ratio preserved.
      expect(resized.x + resized.width / 2, closeTo(160, 1e-6));
      expect(resized.y + resized.height / 2, closeTo(130, 1e-6));
      expect(resized.width / resized.height, closeTo(2, 1e-6));
      expect(resized.width, closeTo(180, 1e-6));
      expect(resized.height, closeTo(90, 1e-6));
    });

    testWidgets('pinch mid-resize cancels and restores initial bounds', (
      tester,
    ) async {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 100,
        height: 80,
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[rect]),
      );
      addTearDown(controller.dispose);
      controller
        ..setTool(MiDrawTool.selection)
        ..selectElement('r1');

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      // Touch SE handle at (204, 184).
      final f1 = await tester.startGesture(const Offset(204, 184), pointer: 1);
      await tester.pump(const Duration(milliseconds: 70));
      await f1.moveTo(const Offset(244, 214));
      await tester.pump();

      expect(controller.getElementById('r1')!.width, closeTo(140, 1e-6));

      final f2 = await tester.startGesture(const Offset(280, 184), pointer: 2);
      await f1.moveBy(const Offset(-15, 0));
      await f2.moveBy(const Offset(15, 0));
      await f1.up();
      await f2.up();
      await tester.pump();

      final restored = controller.getElementById('r1')!;
      expect(restored.x, 100);
      expect(restored.y, 100);
      expect(restored.width, 100);
      expect(restored.height, 80);
      expect(restored.version, 1);
    });

    testWidgets(
      'updates mouse cursor when hovering handles, rotated shapes, and elements',
      (tester) async {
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

        await tester.pumpWidget(_buildCanvasApp(controller: controller));

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: const Offset(10, 10));
        await tester.pump();

        MouseCursor currentCursor() => tester
            .widget<MouseRegion>(
              find
                  .descendant(
                    of: find.byType(MiDrawCanvas),
                    matching: find.byType(MouseRegion),
                  )
                  .first,
            )
            .cursor;

        // Empty space -> defer.
        expect(currentCursor(), MouseCursor.defer);

        // Inside unlocked element -> move.
        await mouse.moveTo(const Offset(160, 140));
        await tester.pump();
        expect(currentCursor(), SystemMouseCursors.move);

        // SE corner handle at (224, 184) -> resizeUpLeftDownRight.
        await mouse.moveTo(const Offset(224, 184));
        await tester.pump();
        expect(currentCursor(), SystemMouseCursors.resizeUpLeftDownRight);

        // E edge handle at (224, 140) -> resizeLeftRight.
        await mouse.moveTo(const Offset(224, 140));
        await tester.pump();
        expect(currentCursor(), SystemMouseCursors.resizeLeftRight);

        // N edge handle at (160, 96) -> resizeUpDown.
        await mouse.moveTo(const Offset(160, 96));
        await tester.pump();
        expect(currentCursor(), SystemMouseCursors.resizeUpDown);

        // Rotation handle at (160, 74) -> grab.
        await mouse.moveTo(const Offset(160, 74));
        await tester.pump();
        expect(currentCursor(), SystemMouseCursors.grab);

        // Rotate element by 90 degrees -> N handle moves to (204, 140) and
        // becomes horizontal (resizeLeftRight).
        controller.updateElement(
          'r1',
          (current) => current.copyWithGeometry(angle: math.pi / 2),
        );
        await tester.pump();
        await mouse.moveTo(const Offset(204, 140));
        await tester.pump();
        expect(currentCursor(), SystemMouseCursors.resizeLeftRight);

        await mouse.removePointer();
      },
    );
  });

  group('MiDrawCanvas linear, freedraw, and text resize (T2.15)', () {
    testWidgets('drags SE handle to resize arrow, freedraw, and text', (
      tester,
    ) async {
      final arrow = ExcalidrawArrowElement(
        id: 'a1',
        x: 50,
        y: 50,
        width: 100,
        height: 60,
        points: const <Point2D>[Point2D(0, 0), Point2D(100, 60)],
      );
      final freedraw = ExcalidrawFreedrawElement(
        id: 'f1',
        x: 50,
        y: 150,
        width: 80,
        height: 40,
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(40, 20),
          Point2D(80, 40),
        ],
        pressures: const <double>[0.3, 0.6, 0.9],
      );
      final text = ExcalidrawTextElement(
        id: 't1',
        x: 200,
        y: 50,
        width: 100,
        height: 25,
        text: 'Sample',
        fontSize: 20,
      );

      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[arrow, freedraw, text],
        ),
      );
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.selection);

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      // 1. Resize arrow via SE handle at (154, 114).
      controller.selectElement('a1');
      await tester.pump();
      final arrowDrag = await tester.startGesture(
        const Offset(154, 114),
        kind: PointerDeviceKind.mouse,
      );
      await arrowDrag.moveTo(const Offset(204, 144));
      await arrowDrag.up();
      await tester.pump();

      final resizedArrow =
          controller.getElementById('a1')! as ExcalidrawArrowElement;
      expect(resizedArrow.width, closeTo(150, 1e-6));
      expect(resizedArrow.height, closeTo(90, 1e-6));
      expect(resizedArrow.points.last.x, closeTo(150, 1e-6));
      expect(resizedArrow.points.last.y, closeTo(90, 1e-6));
      expect(resizedArrow.version, 2);

      // 2. Resize freedraw via SE handle at (134, 194).
      controller.selectElement('f1');
      await tester.pump();
      final freedrawDrag = await tester.startGesture(
        const Offset(134, 194),
        kind: PointerDeviceKind.mouse,
      );
      await freedrawDrag.moveTo(const Offset(214, 234));
      await freedrawDrag.up();
      await tester.pump();

      final resizedFreedraw =
          controller.getElementById('f1')! as ExcalidrawFreedrawElement;
      expect(resizedFreedraw.width, closeTo(160, 1e-6));
      expect(resizedFreedraw.height, closeTo(80, 1e-6));
      expect(resizedFreedraw.pressures, const <double>[0.3, 0.6, 0.9]);
      expect(resizedFreedraw.version, 2);

      // 3. Resize text via SE corner -> scales fontSize; then E edge -> width.
      controller.selectElement('t1');
      await tester.pump();
      final textCorner = await tester.startGesture(
        const Offset(304, 79),
        kind: PointerDeviceKind.mouse,
      );
      await textCorner.moveTo(const Offset(404, 104));
      await textCorner.up();
      await tester.pump();

      final scaledText =
          controller.getElementById('t1')! as ExcalidrawTextElement;
      expect(scaledText.fontSize, closeTo(40, 1e-6));
      expect(scaledText.width, closeTo(200, 1e-6));
      expect(scaledText.autoResize, isTrue);

      // Now E handle is at (404, 75).
      final textEdge = await tester.startGesture(
        const Offset(404, 75),
        kind: PointerDeviceKind.mouse,
      );
      await textEdge.moveTo(const Offset(454, 75));
      await textEdge.up();
      await tester.pump();

      final wrappedText =
          controller.getElementById('t1')! as ExcalidrawTextElement;
      expect(wrappedText.width, closeTo(250, 1e-6));
      expect(wrappedText.fontSize, closeTo(40, 1e-6));
      expect(wrappedText.autoResize, isFalse);
    });
  });

  group('MiDrawCanvas rotation (T2.16)', () {
    testWidgets('drags rotation handle, snaps with Shift, and bumps version', (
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
        clock: () => 8000,
      );
      addTearDown(controller.dispose);
      controller
        ..setTool(MiDrawTool.selection)
        ..selectElement('r1');

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      // Center is (160, 140). Rotation handle is at (160, 74).
      // Dragging to (226, 140) is +90 degrees (+pi/2).
      final drag = await tester.startGesture(
        const Offset(160, 74),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(const Offset(226, 140));
      await tester.pump();

      final during = controller.getElementById('r1')!;
      expect(during.angle, closeTo(math.pi / 2, 1e-6));
      expect(during.version, 1);

      await drag.up();
      await tester.pump();

      final committed = controller.getElementById('r1')!;
      expect(committed.angle, closeTo(math.pi / 2, 1e-6));
      expect(committed.version, 2);
      expect(committed.updated, 8000);

      // Hold Shift and drag slightly off 90 deg -> snaps to 90 deg (pi/2) or
      // 105 deg depending on threshold. At +10 deg from rotated top (226, 140)
      // relative to center (160, 140), raw angle is 100 deg -> snaps to 105 deg.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      final rot2 = await tester.startGesture(
        const Offset(226, 140),
        kind: PointerDeviceKind.mouse,
      );
      const rad10 = 10 * math.pi / 180;
      await rot2.moveTo(
        Offset(160 + 66 * math.cos(rad10), 140 + 66 * math.sin(rad10)),
      );
      await rot2.up();
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

      expect(
        controller.getElementById('r1')!.angle,
        closeTo(105 * math.pi / 180, 1e-6),
      );
    });

    testWidgets('pinch mid-rotation cancels and restores initial angle', (
      tester,
    ) async {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 120,
        height: 80,
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[rect]),
      );
      addTearDown(controller.dispose);
      controller
        ..setTool(MiDrawTool.selection)
        ..selectElement('r1');

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      final f1 = await tester.startGesture(const Offset(160, 74), pointer: 1);
      await tester.pump(const Duration(milliseconds: 70));
      await f1.moveTo(const Offset(226, 140));
      await tester.pump();
      expect(
        controller.getElementById('r1')!.angle,
        closeTo(math.pi / 2, 1e-6),
      );

      final f2 = await tester.startGesture(const Offset(280, 140), pointer: 2);
      await f1.moveBy(const Offset(-15, 0));
      await f2.moveBy(const Offset(15, 0));
      await f1.up();
      await f2.up();
      await tester.pump();

      expect(controller.getElementById('r1')!.angle, 0);
      expect(controller.getElementById('r1')!.version, 1);
    });
  });
}
