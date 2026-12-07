import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

void main() {
  group('FreedrawDrawingSession (T2.06)', () {
    test(
      'records simulated-pressure stroke and skips sub-threshold points',
      () {
        var now = 1000;
        final session = FreedrawDrawingSession(
          random: math.Random(11),
          clock: () => now += 10,
        );

        final draft = session.start(
          startPoint: const Point2D(50, 50),
          style: const EditorStyleState(
            strokeColor: '#e03131',
            strokeWidth: 3,
            opacity: 90,
          ),
          index: 'a3',
        );
        expect(draft.simulatePressure, isTrue);
        expect(draft.pressures, isEmpty);
        expect(draft.lastCommittedPoint, isNull);
        expect(draft.points, const <Point2D>[Point2D(0, 0)]);

        // Duplicate/sub-threshold point (< 1.0 px) is ignored.
        session
          ..addPoint(const Point2D(50.3, 50.4))
          ..addPoint(const Point2D(70, 60))
          ..addPoint(const Point2D(100, 40));

        final finalized = session.finish()!;
        expect(finalized.simulatePressure, isTrue);
        expect(finalized.pressures, isEmpty);
        expect(finalized.points, const <Point2D>[
          Point2D(0, 0),
          Point2D(20, 10),
          Point2D(50, -10),
        ]);
        expect(finalized.width, 50);
        expect(finalized.height, 20);
        expect(finalized.lastCommittedPoint, const Point2D(50, -10));
        expect(session.isActive, isFalse);
      },
    );

    test('records real stylus pressures clamped to 0..1', () {
      final session =
          FreedrawDrawingSession(random: math.Random(22), clock: () => 2000)
            ..start(
              startPoint: const Point2D(10, 20),
              style: const EditorStyleState(),
              simulatePressure: false,
              pressure: 0.25,
            )
            ..addPoint(const Point2D(25, 30), pressure: 0.8)
            ..addPoint(const Point2D(40, 35), pressure: 1.5);

      final finalized = session.finish()!;
      expect(finalized.simulatePressure, isFalse);
      expect(finalized.pressures, <double>[0.25, 0.8, 1]);
      expect(finalized.points.length, finalized.pressures.length);
      expect(finalized.lastCommittedPoint, const Point2D(30, 15));
    });

    test('supports single-point tap and cancel', () {
      final session =
          FreedrawDrawingSession(random: math.Random(33), clock: () => 3000)
            ..start(
              startPoint: const Point2D(10, 10),
              style: const EditorStyleState(),
            );

      final dot = session.finish()!;
      expect(dot.points, const <Point2D>[Point2D(0, 0)]);
      expect(dot.lastCommittedPoint, const Point2D(0, 0));

      session
        ..start(
          startPoint: const Point2D(20, 20),
          style: const EditorStyleState(),
        )
        ..addPoint(const Point2D(40, 40))
        ..cancel();
      expect(session.isActive, isFalse);
      expect(session.finish(), isNull);
    });
  });
}
