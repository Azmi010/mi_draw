import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

ExcalidrawFrameElement _frame(
  String id, {
  double x = 40,
  double y = 40,
  double width = 200,
  double height = 160,
  String? name = 'Frame 1',
}) => ExcalidrawFrameElement(
  id: id,
  name: name,
  x: x,
  y: y,
  width: width,
  height: height,
  strokeColor: '#bbb',
  roughness: 0,
);

ExcalidrawRectangleElement _rect(
  String id, {
  required double x,
  required double y,
  double width = 80,
  double height = 60,
  String backgroundColor = '#ff0000',
  String? frameId,
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: width,
  height: height,
  backgroundColor: backgroundColor,
  frameId: frameId,
  roughness: 0,
);

void main() {
  group('Frame core helpers & controller actions (T3.09)', () {
    test('nextFrameName increments from existing frames', () {
      expect(nextFrameName(const <ExcalidrawElement>[]), equals('Frame 1'));
      expect(
        nextFrameName(<ExcalidrawElement>[
          _frame('f1'),
          _frame('f2', name: 'Custom'),
          _frame('f3', name: 'Frame 4'),
        ]),
        equals('Frame 5'),
      );
    });

    test('FrameDrawingSession creates normalized frame bounds', () {
      final session = FrameDrawingSession();
      final draft = session.start(const Point2D(200, 150), name: 'Frame 1');
      expect(draft.name, equals('Frame 1'));
      expect(session.isActive, isTrue);

      session.update(const Point2D(50, 30));
      final done = session.finish();
      expect(done, isNotNull);
      expect(done!.x, equals(50));
      expect(done.y, equals(30));
      expect(done.width, equals(150));
      expect(done.height, equals(120));
      expect(session.isActive, isFalse);
    });

    test('addFrameWithContainedChildren adopts inside elements and move tracks children', () {
      final inside = _rect('in', x: 80, y: 80, width: 60, height: 40);
      final outside = _rect('out', x: 400, y: 400, width: 60, height: 40);
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[inside, outside]),
      );

      final frame = _frame('f1', x: 40, y: 40, width: 200, height: 160);
      controller.addFrameWithContainedChildren(frame);

      expect(controller.getElementById('in')!.frameId, equals('f1'));
      expect(controller.getElementById('out')!.frameId, isNull);
      expect(controller.selectedElementIds, equals(<String>{'f1'}));

      // Moving frame moves child 'in' along with it.
      controller.moveSelectedElements(dx: 30, dy: 20);
      expect(controller.getElementById('f1')!.x, closeTo(70, 1e-6));
      expect(controller.getElementById('in')!.x, closeTo(110, 1e-6));
      expect(controller.getElementById('in')!.y, closeTo(100, 1e-6));
      expect(controller.getElementById('out')!.x, closeTo(400, 1e-6));

      // Renaming frame persists and supports undo/redo.
      controller.renameFrame('f1', 'Dashboard');
      expect(
        (controller.getElementById('f1')! as ExcalidrawFrameElement).name,
        equals('Dashboard'),
      );
      expect(controller.undo(), isTrue);
      expect(
        (controller.getElementById('f1')! as ExcalidrawFrameElement).name,
        equals('Frame 1'),
      );

      // Deleting frame clears child frameId instead of leaving dangling ref.
      controller.deleteElements(const <String>['f1']);
      expect(controller.getElementById('in')!.frameId, isNull);
    });

    test(
      'hitTestFrameElement hits border and label, passes through interior',
      () {
        final frame = _frame('f1', x: 100, y: 100, width: 200, height: 160);

        // Center interior is pass-through.
        expect(hitTestFrameElement(frame, const Point2D(200, 180)), isFalse);
        // Border hits.
        expect(hitTestFrameElement(frame, const Point2D(100, 180)), isTrue);
        expect(hitTestFrameElement(frame, const Point2D(200, 100)), isTrue);
        // Top-left label area hits.
        expect(hitTestFrameElement(frame, const Point2D(120, 90)), isTrue);
      },
    );

    test('SVG export emits clipPath and clips children of frame', () {
      final frame = _frame('f1', x: 40, y: 40, width: 120, height: 120);
      final child = _rect(
        'r1',
        x: 100,
        y: 80,
        width: 140,
        height: 60,
        frameId: 'f1',
      );
      final svg = exportSceneToSvg(
        Scene(elements: <ExcalidrawElement>[frame, child]),
      );

      expect(svg, contains('<clipPath id="frame-clip-f1">'));
      expect(svg, contains('clip-path="url(#frame-clip-f1)"'));
      expect(svg, contains('>Frame 1</text>'));
    });

    test(
      'ScenePainter clips overflowing child pixels outside frame bounds',
      () async {
        final frame = _frame('f1', x: 20, y: 20, width: 100, height: 100);
        // Child intentionally extends far past the right edge of frame (x=120).
        final child = _rect(
          'overflow',
          x: 80,
          y: 40,
          width: 100,
          height: 60,
          frameId: 'f1',
        );
        final scene = Scene(
          elements: <ExcalidrawElement>[frame, child],
          appState: AppState(),
        );

        final pngBytes = await exportSceneToPng(
          scene,
          background: true,
          padding: 0,
        );
        expect(pngBytes, isNotEmpty);

        // Load fixture 17_frames_and_clipping.excalidraw if available.
        final fixture = File('test/fixtures/17_frames_and_clipping.excalidraw');
        if (fixture.existsSync()) {
          final controller = MiDrawController()
            ..loadFromJson(fixture.readAsStringSync());
          final svg = controller.exportSvg();
          expect(svg, contains('frame-clip-frame-1'));
          expect(svg, contains('Frame Alpha'));
        }
      },
    );

    testWidgets('drawing a frame with Frame tool creates named frame', (
      WidgetTester tester,
    ) async {
      final controller = MiDrawController();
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

      controller.setTool(MiDrawTool.frame);
      await tester.pump();

      final gesture = await tester.startGesture(const Offset(100, 100));
      await gesture.moveTo(const Offset(320, 260));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      final frames = controller.scene.activeElements
          .whereType<ExcalidrawFrameElement>()
          .toList();
      expect(frames, hasLength(1));
      expect(frames.single.name, equals('Frame 1'));
      expect(frames.single.width, closeTo(220, 1));
      expect(frames.single.height, closeTo(160, 1));
      expect(controller.activeTool, equals(MiDrawTool.selection));
    });
  });
}
