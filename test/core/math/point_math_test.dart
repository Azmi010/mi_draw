import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('point_math', () {
    test('distance and squared distance', () {
      const a = Point2D(1, 2);
      const b = Point2D(4, 6);
      expect(pointDistanceSquared(a, b), 25);
      expect(pointDistance(a, b), 5);
      expect(a.distanceSquaredTo(b), 25);
      expect(a.distanceTo(b), 5);
    });

    test('center and lerp', () {
      const a = Point2D(0, 10);
      const b = Point2D(10, 20);
      expect(pointCenter(a, b), const Point2D(5, 15));
      expect(pointLerp(a, b, 0.25), const Point2D(2.5, 12.5));
    });

    test('translate and extension operators', () {
      const p = Point2D(3, 4);
      const v = Vector2D(2, -1);
      expect(pointTranslate(p, v), const Point2D(5, 3));
      expect(p + v, const Point2D(5, 3));
      expect(p - v, const Point2D(1, 5));
      expect(p.toVector(), const Vector2D(3, 4));
    });

    test('pointRotateRadians matches Excalidraw rotation around center', () {
      const center = Point2D(10, 10);
      const point = Point2D(20, 10);

      final rot90 = pointRotateRadians(point, center, math.pi / 2);
      expect(rot90.almostEquals(const Point2D(10, 20)), isTrue);

      final rot180 = point.rotateAround(center, math.pi);
      expect(rot180.almostEquals(const Point2D(0, 10)), isTrue);

      final rotNeg90 = pointRotateDegrees(point, center, -90);
      expect(rotNeg90.almostEquals(const Point2D(10, 0)), isTrue);

      // Zero rotation returns exact point.
      expect(pointRotateRadians(point, center, 0), same(point));
    });

    test('pointScaleFromOrigin scales uniformly and non-uniformly', () {
      const origin = Point2D(10, 20);
      const p = Point2D(15, 30);

      expect(pointScaleFromOrigin(p, origin, 2), const Point2D(20, 40));
      expect(pointScaleFromOrigin(p, origin, 2, -1), const Point2D(20, 10));
    });

    test('pointsAlmostEqual checks epsilon', () {
      const a = Point2D(1, 2);
      const b = Point2D(1 + 1e-7, 2 - 1e-7);
      const c = Point2D(1.01, 2);
      expect(pointsAlmostEqual(a, b), isTrue);
      expect(a.almostEquals(b), isTrue);
      expect(a.almostEquals(c), isFalse);
    });
  });
}
