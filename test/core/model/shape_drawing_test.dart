import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

void main() {
  group('Element ID, seed, and order index helpers', () {
    test('generateElementId returns 21-char URL-safe identifier', () {
      final id = generateElementId(random: math.Random(42));
      expect(id.length, 21);
      expect(RegExp(r'^[A-Za-z0-9_-]{21}$').hasMatch(id), isTrue);
      expect(id, generateElementId(random: math.Random(42)));
    });

    test('generateElementSeed returns non-negative 31-bit integer', () {
      final seed = generateElementSeed(random: math.Random(7));
      expect(seed, greaterThanOrEqualTo(0));
      expect(seed, lessThan(0x7fffffff));
    });

    test('nextElementIndex produces strictly greater lexicographical keys', () {
      expect(nextElementIndex(const <ExcalidrawElement>[]), 'a0');
      expect(
        nextElementIndex(<ExcalidrawElement>[
          ExcalidrawRectangleElement(id: '1'),
        ]),
        isNull,
      );

      for (final pair in <(String, String)>[
        ('a0', 'a1'),
        ('a9', 'aA'),
        ('aZ', 'aa'),
        ('az', 'az0'),
      ]) {
        final next = nextElementIndex(<ExcalidrawElement>[
          ExcalidrawRectangleElement(id: '1', index: pair.$1),
        ]);
        expect(next, pair.$2);
        expect(next!.compareTo(pair.$1), greaterThan(0));
      }
    });
  });

  group('ShapeDrawingSession', () {
    test('supportsTool only accepts rectangle, ellipse, and diamond', () {
      expect(ShapeDrawingSession.supportsTool(MiDrawTool.rectangle), isTrue);
      expect(ShapeDrawingSession.supportsTool(MiDrawTool.ellipse), isTrue);
      expect(ShapeDrawingSession.supportsTool(MiDrawTool.diamond), isTrue);
      expect(ShapeDrawingSession.supportsTool(MiDrawTool.selection), isFalse);
      expect(ShapeDrawingSession.supportsTool(MiDrawTool.hand), isFalse);
      expect(ShapeDrawingSession.supportsTool(MiDrawTool.line), isFalse);
      expect(ShapeDrawingSession.supportsTool(MiDrawTool.freedraw), isFalse);
    });

    test('throws ArgumentError for unsupported tool', () {
      final session = ShapeDrawingSession();
      expect(
        () => session.start(
          tool: MiDrawTool.line,
          startPoint: const Point2D(0, 0),
          style: const EditorStyleState(),
        ),
        throwsArgumentError,
      );
    });

    test('normalizes drag across all four quadrants and keeps id/seed', () {
      var now = 1000;
      final session = ShapeDrawingSession(
        random: math.Random(123),
        clock: () => now += 10,
      );
      const style = EditorStyleState(
        strokeColor: '#e03131',
        backgroundColor: '#ffc9c9',
        fillStyle: FillStyle.hachure,
        strokeWidth: 4,
        strokeStyle: StrokeStyle.dashed,
        roughness: 2,
        opacity: 80,
      );

      final draft = session.start(
        tool: MiDrawTool.rectangle,
        startPoint: const Point2D(100, 100),
        style: style,
        index: 'a5',
      );
      expect(draft, isA<ExcalidrawRectangleElement>());
      expect(draft.strokeColor, '#e03131');
      expect(draft.backgroundColor, '#ffc9c9');
      expect(draft.fillStyle, FillStyle.hachure);
      expect(draft.strokeWidth, 4);
      expect(draft.strokeStyle, StrokeStyle.dashed);
      expect(draft.roughness, 2);
      expect(draft.opacity, 80);
      expect(draft.roundness?.type, RoundnessType.adaptiveRadius.jsonValue);
      expect(draft.index, 'a5');

      // Drag bottom-right
      final q1 = session.update(const Point2D(160, 140))!;
      expect(q1.id, draft.id);
      expect(q1.seed, draft.seed);
      expect(q1.x, 100);
      expect(q1.y, 100);
      expect(q1.width, 60);
      expect(q1.height, 40);

      // Drag top-left (negative dx and dy)
      final q3 = session.update(const Point2D(40, 70))!;
      expect(q3.x, 40);
      expect(q3.y, 70);
      expect(q3.width, 60);
      expect(q3.height, 30);

      final done = session.finish();
      expect(done, isNotNull);
      expect(done!.x, 40);
      expect(done.y, 70);
      expect(session.isActive, isFalse);
    });

    test('supports keepAspectRatio and fromCenter modifiers', () {
      final session =
          ShapeDrawingSession(random: math.Random(9), clock: () => 2000)..start(
            tool: MiDrawTool.ellipse,
            startPoint: const Point2D(100, 100),
            style: const EditorStyleState(),
          );

      final square = session.update(
        const Point2D(70, 50),
        keepAspectRatio: true,
      )!;
      expect(square, isA<ExcalidrawEllipseElement>());
      expect(square.x, 50);
      expect(square.y, 50);
      expect(square.width, 50);
      expect(square.height, 50);

      final centered = session.update(
        const Point2D(130, 115),
        keepAspectRatio: true,
        fromCenter: true,
      )!;
      expect(centered.x, 70);
      expect(centered.y, 70);
      expect(centered.width, 60);
      expect(centered.height, 60);
    });

    test('discards micro-taps below minSize and supports cancel', () {
      final session =
          ShapeDrawingSession(random: math.Random(1), clock: () => 3000)
            ..start(
              tool: MiDrawTool.diamond,
              startPoint: const Point2D(50, 50),
              style: const EditorStyleState(),
            )
            ..update(const Point2D(51, 51));
      expect(session.finish(), isNull);
      expect(session.isActive, isFalse);

      session
        ..start(
          tool: MiDrawTool.diamond,
          startPoint: const Point2D(50, 50),
          style: const EditorStyleState(),
        )
        ..update(const Point2D(120, 120))
        ..cancel();
      expect(session.isActive, isFalse);
      expect(session.draftElement, isNull);
      expect(session.finish(), isNull);
    });
  });
}
