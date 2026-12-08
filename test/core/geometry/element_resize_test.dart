import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

void main() {
  group('element_resize (T2.14)', () {
    test('resizes unrotated shape from corner and edge handles', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 120,
        height: 60,
      );

      final se = resizeShapeElement(
        rect,
        handle: TransformHandleType.se,
        startPointer: const Point2D(220, 160),
        currentPointer: const Point2D(260, 190),
      );
      expect(se.x, closeTo(100, 1e-6));
      expect(se.y, closeTo(100, 1e-6));
      expect(se.width, closeTo(160, 1e-6));
      expect(se.height, closeTo(90, 1e-6));

      final nw = resizeShapeElement(
        rect,
        handle: TransformHandleType.nw,
        startPointer: const Point2D(100, 100),
        currentPointer: const Point2D(80, 90),
      );
      expect(nw.x, closeTo(80, 1e-6));
      expect(nw.y, closeTo(90, 1e-6));
      expect(nw.width, closeTo(140, 1e-6));
      expect(nw.height, closeTo(70, 1e-6));

      final east = resizeShapeElement(
        rect,
        handle: TransformHandleType.e,
        startPointer: const Point2D(220, 130),
        currentPointer: const Point2D(250, 180),
      );
      expect(east.x, closeTo(100, 1e-6));
      expect(east.y, closeTo(100, 1e-6));
      expect(east.width, closeTo(150, 1e-6));
      expect(east.height, closeTo(60, 1e-6));
    });

    test('preserves aspect ratio on corner and edge handles', () {
      // 2:1 aspect ratio.
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 120,
        height: 60,
      );

      // Corner SE dragged to +60 width, +10 height -> height expands to 90.
      final corner = resizeShapeElement(
        rect,
        handle: TransformHandleType.se,
        startPointer: const Point2D(220, 160),
        currentPointer: const Point2D(280, 170),
        keepAspectRatio: true,
      );
      expect(corner.x, closeTo(100, 1e-6));
      expect(corner.y, closeTo(100, 1e-6));
      expect(corner.width, closeTo(180, 1e-6));
      expect(corner.height, closeTo(90, 1e-6));

      // Edge E dragged +40 -> height adjusts symmetrically around cy=130.
      final edge = resizeShapeElement(
        rect,
        handle: TransformHandleType.e,
        startPointer: const Point2D(220, 130),
        currentPointer: const Point2D(260, 130),
        keepAspectRatio: true,
      );
      expect(edge.x, closeTo(100, 1e-6));
      expect(edge.width, closeTo(160, 1e-6));
      expect(edge.height, closeTo(80, 1e-6));
      expect(edge.y, closeTo(90, 1e-6));
    });

    test('resizes from center when fromCenter is true', () {
      final ellipse = ExcalidrawEllipseElement(
        id: 'e1',
        x: 100,
        y: 100,
        width: 100,
        height: 80,
      );

      final resized = resizeShapeElement(
        ellipse,
        handle: TransformHandleType.se,
        startPointer: const Point2D(200, 180),
        currentPointer: const Point2D(220, 190),
        fromCenter: true,
      );
      // Center stays at (150, 140); width +40, height +20.
      expect(resized.x, closeTo(80, 1e-6));
      expect(resized.y, closeTo(90, 1e-6));
      expect(resized.width, closeTo(140, 1e-6));
      expect(resized.height, closeTo(100, 1e-6));

      // Combined proportional + fromCenter.
      final both = resizeShapeElement(
        ellipse,
        handle: TransformHandleType.se,
        startPointer: const Point2D(200, 180),
        currentPointer: const Point2D(250, 185),
        keepAspectRatio: true,
        fromCenter: true,
      );
      expect(both.x + both.width / 2, closeTo(150, 1e-6));
      expect(both.y + both.height / 2, closeTo(140, 1e-6));
      expect(both.width / both.height, closeTo(100 / 80, 1e-6));
    });

    test('keeps opposite corner pinned when resizing rotated shape', () {
      const angle = math.pi / 4;
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 100,
        height: 60,
        angle: angle,
      );
      const center0 = Point2D(150, 130);
      final nwScene0 = pointRotateRadians(
        const Point2D(100, 100),
        center0,
        angle,
      );
      final seScene0 = pointRotateRadians(
        const Point2D(200, 160),
        center0,
        angle,
      );
      // Drag SE outward along rotated local +X by 40 units.
      final seScene1 = pointRotateRadians(
        const Point2D(240, 160),
        center0,
        angle,
      );

      final resized = resizeShapeElement(
        rect,
        handle: TransformHandleType.se,
        startPointer: seScene0,
        currentPointer: seScene1,
      );
      expect(resized.width, closeTo(140, 1e-6));
      expect(resized.height, closeTo(60, 1e-6));

      final center1 = Point2D(
        resized.x + resized.width / 2,
        resized.y + resized.height / 2,
      );
      final nwScene1 = pointRotateRadians(
        Point2D(resized.x, resized.y),
        center1,
        angle,
      );
      expect(nwScene1.x, closeTo(nwScene0.x, 1e-6));
      expect(nwScene1.y, closeTo(nwScene0.y, 1e-6));
    });

    test('normalizes flipped bounds and enforces minSize', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 80,
        height: 60,
      );

      final flipped = resizeShapeElement(
        rect,
        handle: TransformHandleType.se,
        startPointer: const Point2D(180, 160),
        currentPointer: const Point2D(60, 80),
      );
      expect(flipped.x, closeTo(60, 1e-6));
      expect(flipped.y, closeTo(80, 1e-6));
      expect(flipped.width, closeTo(40, 1e-6));
      expect(flipped.height, closeTo(20, 1e-6));

      final clamped = resizeShapeElement(
        rect,
        handle: TransformHandleType.se,
        startPointer: const Point2D(180, 160),
        currentPointer: const Point2D(100, 100),
      );
      expect(clamped.width, minResizeSize);
      expect(clamped.height, minResizeSize);
    });

    test('resizes multi-selection and skips locked elements', () {
      final r1 = ExcalidrawRectangleElement(
        id: 'r1',
        x: 0,
        y: 0,
        width: 50,
        height: 50,
      );
      final r2 = ExcalidrawDiamondElement(
        id: 'r2',
        x: 50,
        y: 50,
        width: 50,
        height: 50,
      );
      final locked = ExcalidrawRectangleElement(
        id: 'locked',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        locked: true,
      );

      final resized = resizeShapeElements(
        <ExcalidrawElement>[r1, r2, locked],
        handle: TransformHandleType.se,
        startPointer: const Point2D(100, 100),
        currentPointer: const Point2D(200, 200),
      );

      expect(resized[0].x, closeTo(0, 1e-6));
      expect(resized[0].y, closeTo(0, 1e-6));
      expect(resized[0].width, closeTo(100, 1e-6));
      expect(resized[0].height, closeTo(100, 1e-6));

      expect(resized[1].x, closeTo(100, 1e-6));
      expect(resized[1].y, closeTo(100, 1e-6));
      expect(resized[1].width, closeTo(100, 1e-6));
      expect(resized[1].height, closeTo(100, 1e-6));

      expect(resized[2], locked);
    });
  });

  group('element_resize linear, freedraw, and text (T2.15)', () {
    test('resizes linear element points, bounds, and lastCommittedPoint', () {
      final arrow = ExcalidrawArrowElement(
        id: 'a1',
        x: 100,
        y: 100,
        width: 100,
        height: 50,
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(50, 25),
          Point2D(100, 50),
        ],
        lastCommittedPoint: const Point2D(100, 50),
      );

      final resized = resizeElement(
        arrow,
        handle: TransformHandleType.se,
        startPointer: const Point2D(200, 150),
        currentPointer: const Point2D(300, 200),
      ) as ExcalidrawArrowElement;

      expect(resized.x, closeTo(100, 1e-6));
      expect(resized.y, closeTo(100, 1e-6));
      expect(resized.width, closeTo(200, 1e-6));
      expect(resized.height, closeTo(100, 1e-6));
      expect(resized.points, const <Point2D>[
        Point2D(0, 0),
        Point2D(100, 50),
        Point2D(200, 100),
      ]);
      expect(resized.lastCommittedPoint, const Point2D(200, 100));
    });

    test('flips linear element when dragged past opposite side', () {
      final line = ExcalidrawLineElement(
        id: 'l1',
        x: 100,
        y: 100,
        width: 100,
        height: 50,
        points: const <Point2D>[Point2D(0, 0), Point2D(100, 50)],
      );

      final flipped = resizeElement(
        line,
        handle: TransformHandleType.se,
        startPointer: const Point2D(200, 150),
        currentPointer: const Point2D(60, 150),
      ) as ExcalidrawLineElement;

      expect(flipped.x, closeTo(100, 1e-6));
      expect(flipped.y, closeTo(100, 1e-6));
      expect(flipped.width, closeTo(40, 1e-6));
      expect(flipped.height, closeTo(50, 1e-6));
      expect(flipped.points.first, const Point2D(0, 0));
      expect(flipped.points.last.x, closeTo(-40, 1e-6));
      expect(flipped.points.last.y, closeTo(50, 1e-6));
    });

    test('vertical line resized with S handle keeps zero width', () {
      final vLine = ExcalidrawLineElement(
        id: 'vl1',
        x: 50,
        y: 50,
        width: 0,
        height: 80,
        points: const <Point2D>[Point2D(0, 0), Point2D(0, 80)],
      );

      final resized = resizeElement(
        vLine,
        handle: TransformHandleType.s,
        startPointer: const Point2D(50, 130),
        currentPointer: const Point2D(50, 170),
      ) as ExcalidrawLineElement;

      expect(resized.width, 0);
      expect(resized.height, closeTo(120, 1e-6));
      expect(resized.points, const <Point2D>[Point2D(0, 0), Point2D(0, 120)]);
    });

    test('resizes freedraw points while preserving pressures', () {
      final freedraw = ExcalidrawFreedrawElement(
        id: 'f1',
        x: 20,
        y: 30,
        width: 40,
        height: 20,
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(20, 10),
          Point2D(40, 20),
        ],
        pressures: const <double>[0.2, 0.5, 0.8],
      );

      final resized = resizeElement(
        freedraw,
        handle: TransformHandleType.se,
        startPointer: const Point2D(60, 50),
        currentPointer: const Point2D(100, 90),
      ) as ExcalidrawFreedrawElement;

      expect(resized.x, closeTo(20, 1e-6));
      expect(resized.y, closeTo(30, 1e-6));
      expect(resized.width, closeTo(80, 1e-6));
      expect(resized.height, closeTo(60, 1e-6));
      expect(resized.points, const <Point2D>[
        Point2D(0, 0),
        Point2D(40, 30),
        Point2D(80, 60),
      ]);
      expect(resized.pressures, const <double>[0.2, 0.5, 0.8]);
    });

    test(
      'resizes text fontSize on corner and width/autoResize on E/W edge',
      () {
        final text = ExcalidrawTextElement(
          id: 't1',
          x: 100,
          y: 100,
          width: 100,
          height: 25,
          text: 'Hello',
          fontSize: 20,
        );

        // Corner SE dragged to double height -> fontSize doubles to 40.
        final corner = resizeElement(
          text,
          handle: TransformHandleType.se,
          startPointer: const Point2D(200, 125),
          currentPointer: const Point2D(300, 150),
        ) as ExcalidrawTextElement;
        expect(corner.fontSize, closeTo(40, 1e-6));
        expect(corner.width, closeTo(200, 1e-6));
        expect(corner.height, closeTo(50, 1e-6));
        expect(corner.autoResize, isTrue);

        // Corner clamped to minResizeFontSize (4).
        final tiny = resizeElement(
          text,
          handle: TransformHandleType.se,
          startPointer: const Point2D(200, 125),
          currentPointer: const Point2D(101, 101),
        ) as ExcalidrawTextElement;
        expect(tiny.fontSize, minResizeFontSize);
        expect(tiny.x, closeTo(100, 1e-6));
        expect(tiny.y, closeTo(100, 1e-6));

        // Horizontal edge E changes width and sets autoResize = false.
        final edge = resizeElement(
          text,
          handle: TransformHandleType.e,
          startPointer: const Point2D(200, 112.5),
          currentPointer: const Point2D(260, 112.5),
        ) as ExcalidrawTextElement;
        expect(edge.width, closeTo(160, 1e-6));
        expect(edge.height, 25);
        expect(edge.fontSize, 20);
        expect(edge.autoResize, isFalse);

        // Vertical edge N leaves text unchanged.
        final vEdge = resizeElement(
          text,
          handle: TransformHandleType.n,
          startPointer: const Point2D(150, 100),
          currentPointer: const Point2D(150, 80),
        );
        expect(vEdge, text);
      },
    );

    test('resizes mixed multi-selection (shape, line, text) together', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 0,
        y: 0,
        width: 50,
        height: 50,
      );
      final line = ExcalidrawLineElement(
        id: 'l1',
        x: 50,
        y: 0,
        width: 50,
        height: 50,
        points: const <Point2D>[Point2D(0, 0), Point2D(50, 50)],
      );
      final text = ExcalidrawTextElement(
        id: 't1',
        x: 0,
        y: 50,
        width: 100,
        height: 50,
        text: 'Hi',
        fontSize: 20,
      );

      final resized = resizeElements(
        <ExcalidrawElement>[rect, line, text],
        handle: TransformHandleType.se,
        startPointer: const Point2D(100, 100),
        currentPointer: const Point2D(200, 200),
      );

      expect(resized[0].width, closeTo(100, 1e-6));
      expect(resized[0].height, closeTo(100, 1e-6));

      final resizedLine = resized[1] as ExcalidrawLineElement;
      expect(resizedLine.x, closeTo(100, 1e-6));
      expect(resizedLine.points, const <Point2D>[
        Point2D(0, 0),
        Point2D(100, 100),
      ]);

      final resizedText = resized[2] as ExcalidrawTextElement;
      expect(resizedText.y, closeTo(100, 1e-6));
      expect(resizedText.fontSize, closeTo(40, 1e-6));
    });
  });
}
