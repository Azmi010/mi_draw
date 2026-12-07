import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

void main() {
  group('LinearDrawingSession (T2.05)', () {
    test('supportsTool only accepts line and arrow', () {
      expect(LinearDrawingSession.supportsTool(MiDrawTool.line), isTrue);
      expect(LinearDrawingSession.supportsTool(MiDrawTool.arrow), isTrue);
      expect(LinearDrawingSession.supportsTool(MiDrawTool.rectangle), isFalse);
      expect(LinearDrawingSession.supportsTool(MiDrawTool.freedraw), isFalse);
    });

    test('throws ArgumentError for non-linear tools', () {
      final session = LinearDrawingSession();
      expect(
        () => session.start(
          tool: MiDrawTool.rectangle,
          startPoint: const Point2D(0, 0),
          style: const EditorStyleState(),
        ),
        throwsArgumentError,
      );
    });

    test('2-point drag completes immediately on endPointer', () {
      var now = 1000;
      final session = LinearDrawingSession(
        random: math.Random(1),
        clock: () => now += 10,
      );

      final draft = session.start(
        tool: MiDrawTool.arrow,
        startPoint: const Point2D(20, 30),
        style: const EditorStyleState(
          strokeColor: '#1971c2',
          endArrowhead: Arrowhead.triangle,
        ),
        index: 'a2',
      );
      expect(draft, isA<ExcalidrawArrowElement>());
      expect(draft.endArrowhead, Arrowhead.triangle);
      expect(draft.startArrowhead, isNull);
      expect(draft.index, 'a2');

      session.updateDrag(const Point2D(120, 80));
      final result = session.endPointer(const Point2D(120, 80));

      expect(result.isMultiPoint, isFalse);
      expect(result.completed, isNotNull);
      final arrow = result.completed! as ExcalidrawArrowElement;
      expect(arrow.x, 20);
      expect(arrow.y, 30);
      expect(arrow.width, 100);
      expect(arrow.height, 50);
      expect(arrow.points, const <Point2D>[Point2D(0, 0), Point2D(100, 50)]);
      expect(session.isActive, isFalse);
    });

    test('short tap enters multi-point mode and commits vertices', () {
      final session =
          LinearDrawingSession(random: math.Random(2), clock: () => 5000)
            ..start(
              tool: MiDrawTool.line,
              startPoint: const Point2D(10, 10),
              style: const EditorStyleState(),
            );

      final firstUp = session.endPointer(const Point2D(11, 11));
      expect(firstUp.completed, isNull);
      expect(firstUp.isMultiPoint, isTrue);
      expect(session.isMultiPoint, isTrue);
      expect(session.committedPointCount, 1);

      // Hover updates trailing preview without committing.
      final hovered = session.updateHover(const Point2D(60, 10))!;
      expect(hovered.points, hasLength(2));
      expect(session.committedPointCount, 1);

      // Tap #2 commits vertex (50, 0) relative to origin (10, 10).
      session
        ..start(
          tool: MiDrawTool.line,
          startPoint: const Point2D(60, 10),
          style: const EditorStyleState(),
        )
        ..endPointer(const Point2D(60, 10));
      expect(session.committedPointCount, 2);

      // Tap #3 commits vertex (50, 40) relative to origin (10, 10).
      session
        ..start(
          tool: MiDrawTool.line,
          startPoint: const Point2D(60, 50),
          style: const EditorStyleState(),
        )
        ..endPointer(const Point2D(60, 50));
      expect(session.committedPointCount, 3);

      // Hovering elsewhere before finishing is discarded by finishMultiPoint().
      session.updateHover(const Point2D(200, 200));
      final finalized = session.finishMultiPoint()!;
      expect(finalized, isA<ExcalidrawLineElement>());
      expect(finalized.points, const <Point2D>[
        Point2D(0, 0),
        Point2D(50, 0),
        Point2D(50, 40),
      ]);
      expect(finalized.width, 50);
      expect(finalized.height, 40);
      expect(session.isActive, isFalse);
    });

    test('supports 15-degree angle snapping and single-point discard', () {
      final session =
          LinearDrawingSession(random: math.Random(3), clock: () => 6000)
            ..start(
              tool: MiDrawTool.line,
              startPoint: const Point2D(100, 100),
              style: const EditorStyleState(),
            );

      // Slight angle (~3 deg) snaps to horizontal (0 deg).
      final snapped = session.updateDrag(
        const Point2D(200, 105),
        snapAngle: true,
      )!;
      expect(snapped.points.last.x, closeTo(100.1249, 1e-3));
      expect(snapped.points.last.y, closeTo(0, 1e-6));

      // Tap without adding a second point -> finishMultiPoint returns null.
      session.endPointer(const Point2D(100, 100));
      expect(session.finishMultiPoint(), isNull);
      expect(session.isActive, isFalse);
    });
  });
}
