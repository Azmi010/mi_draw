import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  Scene buildTestScene() => Scene(
    appState: AppState(gridModeEnabled: true),
    elements: <ExcalidrawElement>[
      ExcalidrawRectangleElement(
        id: 'rect-1',
        x: 50,
        y: 50,
        width: 100,
        height: 80,
        roughness: 0,
        backgroundColor: '#4dabf7',
      ),
    ],
  );

  testWidgets('pans with single pointer drag', (tester) async {
    SceneViewport? latest;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 300,
            child: MiDrawViewer(
              scene: buildTestScene(),
              onViewportChanged: (v) => latest = v,
            ),
          ),
        ),
      ),
    );

    await tester.drag(find.byType(MiDrawViewer), const Offset(60, -25));
    await tester.pump();

    expect(latest, isNotNull);
    expect(latest!.scrollX, closeTo(60, 1e-6));
    expect(latest!.scrollY, closeTo(-25, 1e-6));
    expect(latest!.zoom, 1.0);
  });

  testWidgets('pinch-to-zoom and 2-to-1 finger continuation', (tester) async {
    SceneViewport? latest;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 300,
            child: MiDrawViewer(
              scene: buildTestScene(),
              onViewportChanged: (v) => latest = v,
            ),
          ),
        ),
      ),
    );

    final f1 = await tester.startGesture(const Offset(180, 150));
    final f2 = await tester.startGesture(const Offset(220, 150));
    await tester.pump();

    // Spread fingers apart from distance 40 to 80 (2x zoom around (200, 150)).
    await f1.moveTo(const Offset(160, 150));
    await f2.moveTo(const Offset(240, 150));
    await tester.pump();

    expect(latest, isNotNull);
    expect(latest!.zoom, closeTo(2, 0.05));

    // Lift finger 2, then pan with remaining finger 1.
    await f2.up();
    await tester.pump();
    final scrollBefore = latest!.scrollX;
    await f1.moveBy(const Offset(40, 0));
    await tester.pump();

    // Screen delta +40 at zoom 2.0 => +20 scene units.
    expect(latest!.scrollX, closeTo(scrollBefore + 20, 0.5));
    await f1.up();
  });

  testWidgets('supports native trackpad PointerPanZoom events', (tester) async {
    SceneViewport? latest;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 300,
            child: MiDrawViewer(
              scene: buildTestScene(),
              onViewportChanged: (v) => latest = v,
            ),
          ),
        ),
      ),
    );

    final center = tester.getCenter(find.byType(MiDrawViewer));
    final panZoom = TestPointer(1, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(panZoom.panZoomStart(center));
    await tester.sendEventToBinding(
      panZoom.panZoomUpdate(center, pan: const Offset(30, 15), scale: 1.5),
    );
    await tester.sendEventToBinding(panZoom.panZoomEnd());
    await tester.pump();

    expect(latest, isNotNull);
    expect(latest!.zoom, closeTo(1.5, 1e-6));
  });

  testWidgets('supports mouse wheel pan and Ctrl+wheel focal zoom', (
    tester,
  ) async {
    SceneViewport? latest;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 300,
            child: MiDrawViewer(
              scene: buildTestScene(),
              onViewportChanged: (v) => latest = v,
            ),
          ),
        ),
      ),
    );

    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(const Offset(200, 150)));
    await tester.sendEventToBinding(mouse.scroll(const Offset(20, 40)));
    await tester.pump();

    expect(latest, isNotNull);
    expect(latest!.scrollX, closeTo(-20, 1e-6));
    expect(latest!.scrollY, closeTo(-40, 1e-6));
    expect(latest!.zoom, 1.0);

    // Ctrl + scroll up zooms in around cursor.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -100)));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(latest!.zoom, greaterThan(1.0));
  });

  testWidgets('supports Web PointerScaleEvent focal zoom', (tester) async {
    SceneViewport? latest;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 300,
            child: MiDrawViewer(
              scene: buildTestScene(),
              onViewportChanged: (v) => latest = v,
            ),
          ),
        ),
      ),
    );

    final trackpad = TestPointer(1, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(trackpad.hover(const Offset(100, 100)));
    await tester.sendEventToBinding(
      const PointerScaleEvent(position: Offset(100, 100), scale: 2),
    );
    await tester.pump();

    expect(latest, isNotNull);
    expect(latest!.zoom, closeTo(2, 1e-6));
  });

  testWidgets('wins gesture arena over ancestor SingleChildScrollView', (
    tester,
  ) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    SceneViewport? latest;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scrollController,
            child: Column(
              children: [
                SizedBox(
                  width: 400,
                  height: 300,
                  child: MiDrawViewer(
                    scene: buildTestScene(),
                    onViewportChanged: (v) => latest = v,
                  ),
                ),
                const SizedBox(height: 1000),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.drag(find.byType(MiDrawViewer), const Offset(0, -80));
    await tester.pump();

    expect(scrollController.offset, 0.0);
    expect(latest, isNotNull);
    expect(latest!.scrollY, closeTo(-80, 1e-6));
  });

  testWidgets('respects enablePan and enableZoom flags', (tester) async {
    SceneViewport? latest;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 300,
            child: MiDrawViewer(
              scene: buildTestScene(),
              enablePan: false,
              enableZoom: false,
              onViewportChanged: (v) => latest = v,
            ),
          ),
        ),
      ),
    );

    await tester.drag(find.byType(MiDrawViewer), const Offset(50, 50));
    await tester.pump();
    expect(latest, isNull);
  });

  testWidgets('fitToContentOnInit fits large scene on first layout', (
    tester,
  ) async {
    final largeScene = Scene(
      elements: <ExcalidrawElement>[
        ExcalidrawRectangleElement(
          id: 'big',
          x: 0,
          y: 0,
          width: 2000,
          height: 1000,
        ),
      ],
    );
    SceneViewport? latest;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 300,
            child: MiDrawViewer(
              scene: largeScene,
              fitToContentOnInit: true,
              onViewportChanged: (v) => latest = v,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(latest, isNotNull);
    // Available width 352 / 2000 = 0.176, height 252 / 1000 = 0.252 -> 0.176.
    expect(latest!.zoom, closeTo(352 / 2000, 1e-6));
    expect(latest!.sceneCenter.x, closeTo(1000, 1e-6));
    expect(latest!.sceneCenter.y, closeTo(500, 1e-6));
  });

  testWidgets(
    'controller fitToContent and reset work for empty and large scenes',
    (tester) async {
      final controller = MiDrawViewerController();
      addTearDown(controller.dispose);

      final largeScene = Scene(
        elements: <ExcalidrawElement>[
          ExcalidrawRectangleElement(
            id: 'big',
            x: 200,
            y: 100,
            width: 1600,
            height: 1200,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 300,
              child: MiDrawViewer(scene: largeScene, controller: controller),
            ),
          ),
        ),
      );

      controller.fitToContent(largeScene);
      await tester.pump();
      // Available: 352/1600 = 0.22, 252/1200 = 0.21 -> 0.21.
      expect(controller.viewport.zoom, closeTo(252 / 1200, 1e-6));
      expect(controller.viewport.sceneCenter.x, closeTo(1000, 1e-6));
      expect(controller.viewport.sceneCenter.y, closeTo(700, 1e-6));

      // Fit to empty scene resets zoom to 1 and centers on origin.
      controller.fitToContent(Scene());
      await tester.pump();
      expect(controller.viewport.zoom, 1.0);
      expect(controller.viewport.sceneCenter.x, closeTo(0, 1e-6));
      expect(controller.viewport.sceneCenter.y, closeTo(0, 1e-6));

      controller.reset();
      await tester.pump();
      expect(controller.viewport.scrollX, 0.0);
      expect(controller.viewport.scrollY, 0.0);
      expect(controller.viewport.zoom, 1.0);
    },
  );
}
