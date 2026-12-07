import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

Widget _buildTestApp({
  required MiDrawController controller,
  CanvasGestureConfig config = const CanvasGestureConfig(),
  CanvasGestureCallbacks callbacks = const CanvasGestureCallbacks(),
  int Function()? clock,
}) => MaterialApp(
  home: Scaffold(
    body: SizedBox(
      width: 400,
      height: 400,
      child: MiDrawGestureSurface(
        controller: controller,
        config: config,
        callbacks: callbacks,
        clock: clock,
        autofocus: true,
        child: const SizedBox.expand(),
      ),
    ),
  ),
);

void main() {
  group('MiDrawGestureSurface & MiDrawGestureRecognizer (T2.03)', () {
    testWidgets(
      'C1: pinch within 55ms prevents stray stroke; >22dp or >55ms retro-commits',
      (tester) async {
        var nowMs = 1000;
        final controller = MiDrawController();
        addTearDown(controller.dispose);
        controller.setTool(MiDrawTool.freedraw);

        final starts = <CanvasGestureSample>[];
        final updates = <CanvasGestureSample>[];
        final ends = <CanvasGestureSample>[];
        final conflicts = <String>[];

        await tester.pumpWidget(
          _buildTestApp(
            controller: controller,
            clock: () => nowMs,
            callbacks: CanvasGestureCallbacks(
              onActionStart: (_, sample) => starts.add(sample),
              onActionUpdate: (_, sample) => updates.add(sample),
              onActionEnd: (_, sample) => ends.add(sample),
              onConflictDetected: conflicts.add,
            ),
          ),
        );

        // 1. Two-finger pinch within 20ms -> 0 stray strokes.
        final g1 = await tester.startGesture(
          const Offset(150, 150),
          pointer: 1,
        );
        nowMs += 20;
        final g2 = await tester.startGesture(
          const Offset(250, 150),
          pointer: 2,
        );
        await g1.moveBy(const Offset(-20, 0));
        await g2.moveBy(const Offset(20, 0));
        await tester.pump();

        expect(starts, isEmpty);
        expect(conflicts, contains('pinch_prevented_stray_stroke'));
        expect(controller.viewport.zoom, greaterThan(1.0));

        await g1.up();
        await g2.up();
        await tester.pump();

        // 2. Single touch moving >= 22dp before 55ms -> commits immediately with
        // buffered initial sample preserved.
        final g3 = await tester.startGesture(
          const Offset(100, 100),
          pointer: 3,
        );
        nowMs += 10;
        await g3.moveBy(const Offset(10, 0));
        expect(starts, isEmpty);
        await g3.moveBy(const Offset(15, 0)); // total 25dp >= 22dp
        expect(starts, hasLength(1));
        expect(starts.first.screenPosition, const Offset(100, 100));
        expect(updates, hasLength(2));
        await g3.up();
        expect(ends, hasLength(1));

        // 3. Single touch held for 55ms -> timer commits retroactively.
        starts.clear();
        final g4 = await tester.startGesture(const Offset(50, 50), pointer: 4);
        expect(starts, isEmpty);
        await tester.pump(const Duration(milliseconds: 60));
        expect(starts, hasLength(1));
        await g4.up();
      },
    );

    testWidgets('C2: 2->1 finger lift stays locked in pan without drawing', (
      tester,
    ) async {
      final controller = MiDrawController();
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.freedraw);

      var actionStarts = 0;
      await tester.pumpWidget(
        _buildTestApp(
          controller: controller,
          callbacks: CanvasGestureCallbacks(
            onActionStart: (_, _) => actionStarts++,
          ),
        ),
      );

      final g1 = await tester.startGesture(const Offset(150, 200), pointer: 1);
      final g2 = await tester.startGesture(const Offset(250, 200), pointer: 2);
      await tester.pump();

      // Lift finger #2, keep moving finger #1.
      await g2.up();
      final scrollBefore = controller.viewport.scrollX;
      await g1.moveBy(const Offset(40, 0));
      await tester.pump();

      expect(actionStarts, 0);
      expect(controller.viewport.scrollX, isNot(scrollBefore));

      await g1.up();
      await tester.pump();
    });

    testWidgets('C3: wins arena against ancestor SingleChildScrollView', (
      tester,
    ) async {
      final scrollController = ScrollController();
      addTearDown(scrollController.dispose);
      final controller = MiDrawController();
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.freedraw);

      var drawnUpdates = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scrollController,
              child: Column(
                children: <Widget>[
                  SizedBox(
                    width: 400,
                    height: 300,
                    child: MiDrawGestureSurface(
                      controller: controller,
                      callbacks: CanvasGestureCallbacks(
                        onActionUpdate: (_, _) => drawnUpdates++,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  const SizedBox(height: 800),
                ],
              ),
            ),
          ),
        ),
      );

      final g = await tester.startGesture(const Offset(200, 150));
      await tester.pump(const Duration(milliseconds: 60));
      await g.moveBy(const Offset(0, 80));
      await g.up();
      await tester.pump();

      expect(drawnUpdates, greaterThan(0));
      expect(scrollController.offset, 0.0);
    });

    testWidgets(
      'C4 & C5: passive double-tap, mouse/stylus 0ms path, and trackpad pan-zoom',
      (tester) async {
        var nowMs = 5000;
        final controller = MiDrawController();
        addTearDown(controller.dispose);
        controller.setTool(MiDrawTool.selection);

        var starts = 0;
        var doubleTaps = 0;
        await tester.pumpWidget(
          _buildTestApp(
            controller: controller,
            clock: () => nowMs,
            callbacks: CanvasGestureCallbacks(
              onActionStart: (_, _) => starts++,
              onDoubleTap: (_) => doubleTaps++,
            ),
          ),
        );

        // Mouse primary button commits immediately at 0ms.
        final mouse = await tester.startGesture(
          const Offset(120, 120),
          kind: PointerDeviceKind.mouse,
        );
        expect(starts, 1);
        await mouse.up();

        // Second tap within 300ms triggers passive double-tap.
        nowMs += 150;
        final mouse2 = await tester.startGesture(
          const Offset(122, 122),
          kind: PointerDeviceKind.mouse,
        );
        await mouse2.up();
        expect(doubleTaps, 1);

        // Trackpad PointerPanZoomStart/Update/End zooms & pans.
        final panZoom = TestPointer(10, PointerDeviceKind.trackpad);
        await tester.sendEventToBinding(
          panZoom.panZoomStart(const Offset(200, 200)),
        );
        await tester.sendEventToBinding(
          panZoom.panZoomUpdate(
            const Offset(200, 200),
            pan: const Offset(20, 10),
            scale: 1.5,
          ),
        );
        await tester.sendEventToBinding(panZoom.panZoomEnd());
        await tester.pump();
        expect(controller.viewport.zoom, closeTo(1.5, 1e-6));
      },
    );

    testWidgets('C6 & C7: PointerCancel rollback and hybrid palm rejection', (
      tester,
    ) async {
      var nowMs = 10000;
      final controller = MiDrawController();
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.freedraw);

      var starts = 0;
      var cancels = 0;
      final conflicts = <String>[];

      await tester.pumpWidget(
        _buildTestApp(
          controller: controller,
          clock: () => nowMs,
          callbacks: CanvasGestureCallbacks(
            onActionStart: (_, _) => starts++,
            onActionCancel: (_) => cancels++,
            onConflictDetected: conflicts.add,
          ),
        ),
      );

      // Large radiusMajor touch is rejected as palm.
      tester.binding.handlePointerEvent(
        const PointerDownEvent(
          pointer: 20,
          position: Offset(100, 100),
          radiusMajor: 30,
        ),
      );
      tester.binding.handlePointerEvent(
        const PointerUpEvent(pointer: 20, position: Offset(100, 100)),
      );
      expect(starts, 0);
      expect(conflicts, contains('palm_rejected'));

      // Stylus stroke commits at 0ms, then touch within 350ms cooldown is
      // rejected as palm.
      final stylus = await tester.startGesture(
        const Offset(100, 100),
        kind: PointerDeviceKind.stylus,
        pointer: 21,
      );
      expect(starts, 1);
      await stylus.cancel();
      expect(cancels, 1);

      nowMs += 100; // within 350ms cooldown
      final palmTouch = await tester.startGesture(
        const Offset(180, 180),
        pointer: 22,
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(starts, 1);
      expect(conflicts.where((c) => c == 'palm_rejected'), hasLength(2));
      await palmTouch.up();
    });
  });
}
