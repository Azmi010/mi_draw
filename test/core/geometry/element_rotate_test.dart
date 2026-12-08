import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

void main() {
  group('element_rotate (T2.16)', () {
    test('normalizeRotationAngle wraps into [0, 2*pi)', () {
      expect(normalizeRotationAngle(0), 0);
      expect(normalizeRotationAngle(2 * math.pi), 0);
      expect(
        normalizeRotationAngle(-math.pi / 2),
        closeTo(3 * math.pi / 2, 1e-12),
      );
      expect(
        normalizeRotationAngle(5 * math.pi / 2),
        closeTo(math.pi / 2, 1e-12),
      );
    });

    test('rotates single element around its center and skips locked', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 100,
        height: 60,
      );
      // Center is (150, 130). Start above center (150, 78) -> right (202, 130)
      // is +90 deg (+pi/2).
      final rotated = rotateElement(
        rect,
        startPointer: const Point2D(150, 78),
        currentPointer: const Point2D(202, 130),
      );
      expect(rotated.angle, closeTo(math.pi / 2, 1e-6));
      expect(rotated.x, 100);
      expect(rotated.y, 100);

      final locked = rect.copyWith(locked: true);
      expect(
        rotateElement(
          locked,
          startPointer: const Point2D(150, 78),
          currentPointer: const Point2D(202, 130),
        ),
        locked,
      );
    });

    test('snaps single element angle to 15-degree increments', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 100,
        height: 60,
        angle: 12 * math.pi / 180,
      );
      // Center is (150, 130). Drag +20 deg clockwise from top (0 deg -> 20 deg):
      // raw = 12 + 20 = 32 deg -> snaps to 30 deg (pi/6).
      const radius = 50.0;
      const start = Point2D(150, 130 - radius);
      const rad20 = 20 * math.pi / 180;
      final current = Point2D(
        150 + radius * math.sin(rad20),
        130 - radius * math.cos(rad20),
      );

      final snapped = rotateElement(
        rect,
        startPointer: start,
        currentPointer: current,
        snapAngle: true,
      );
      expect(snapped.angle, closeTo(30 * math.pi / 180, 1e-6));
    });

    test('rotates multi-selection around common center with optional snap', () {
      final r1 = ExcalidrawRectangleElement(
        id: 'r1',
        x: 0,
        y: 0,
        width: 40,
        height: 40,
      );
      final r2 = ExcalidrawRectangleElement(
        id: 'r2',
        x: 60,
        y: 0,
        width: 40,
        height: 40,
      );
      // Common bounds: (0, 0)..(100, 40), center = (50, 20).
      // r1 center = (20, 20), r2 center = (80, 20).
      // Rotate +90 deg clockwise around (50, 20):
      // r1 center -> (50, -10), r2 center -> (50, 50).
      final rotated = rotateElements(
        <ExcalidrawElement>[r1, r2],
        startPointer: const Point2D(50, -20),
        currentPointer: const Point2D(90, 20),
      );

      final out1 = rotated[0];
      final out2 = rotated[1];
      expect(out1.angle, closeTo(math.pi / 2, 1e-6));
      expect(out1.x + out1.width / 2, closeTo(50, 1e-6));
      expect(out1.y + out1.height / 2, closeTo(-10, 1e-6));

      expect(out2.angle, closeTo(math.pi / 2, 1e-6));
      expect(out2.x + out2.width / 2, closeTo(50, 1e-6));
      expect(out2.y + out2.height / 2, closeTo(50, 1e-6));

      // With snapAngle: +10 deg snaps to +15 deg.
      const rad10 = 10 * math.pi / 180;
      final snapped = rotateElements(
        <ExcalidrawElement>[r1, r2],
        startPointer: const Point2D(50, -30),
        currentPointer: Point2D(
          50 + 50 * math.sin(rad10),
          20 - 50 * math.cos(rad10),
        ),
        snapAngle: true,
      );
      expect(snapped[0].angle, closeTo(15 * math.pi / 180, 1e-6));
    });
  });
}
