import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('Vector2D', () {
    test('constructors and basic properties', () {
      const v = Vector2D(3, 4);
      expect(v.lengthSquared, 25);
      expect(v.length, 5);
      expect(v.toPoint(), const Point2D(3, 4));

      final fromPts = Vector2D.fromPoints(
        const Point2D(1, 2),
        const Point2D(4, 6),
      );
      expect(fromPts, v);

      final fromPt = Vector2D.fromPoint(const Point2D(3, 4));
      expect(fromPt, v);

      final fromAngle = Vector2D.fromAngle(math.pi / 2, 3);
      expect(fromAngle.almostEquals(const Vector2D(0, 3)), isTrue);
    });

    test('normalized handles non-zero and zero vectors', () {
      const v = Vector2D(3, 4);
      expect(v.normalized().almostEquals(const Vector2D(0.6, 0.8)), isTrue);
      expect(Vector2D.zero.normalized(), Vector2D.zero);
      expect(const Vector2D(1e-9, -1e-9).normalized(), Vector2D.zero);
    });

    test('dot, cross, perpendicular, and angles', () {
      expect(Vector2D.unitX.dot(Vector2D.unitY), 0);
      expect(const Vector2D(2, 3).dot(const Vector2D(4, -1)), 5);

      expect(Vector2D.unitX.cross(Vector2D.unitY), 1);
      expect(Vector2D.unitY.cross(Vector2D.unitX), -1);

      expect(Vector2D.unitX.perpendicular(), Vector2D.unitY);
      expect(Vector2D.unitY.angle, closeTo(math.pi / 2, defaultMathEpsilon));
      expect(
        Vector2D.unitX.angleTo(Vector2D.unitY),
        closeTo(math.pi / 2, defaultMathEpsilon),
      );
      expect(
        Vector2D.unitY.angleTo(Vector2D.unitX),
        closeTo(-math.pi / 2, defaultMathEpsilon),
      );
    });

    test('rotate and lerp', () {
      final rotated = Vector2D.unitX.rotate(math.pi / 2);
      expect(rotated.almostEquals(Vector2D.unitY), isTrue);

      const a = Vector2D.zero;
      const b = Vector2D(10, 20);
      expect(a.lerp(b, 0.5), const Vector2D(5, 10));
    });

    test('arithmetic operators and equality', () {
      const a = Vector2D(2, 3);
      const b = Vector2D(5, -1);

      expect(a + b, const Vector2D(7, 2));
      expect(a - b, const Vector2D(-3, 4));
      expect(-a, const Vector2D(-2, -3));
      expect(a * 2, const Vector2D(4, 6));
      expect(const Vector2D(4, 6) / 2, a);
      expect(a.hashCode, const Vector2D(2, 3).hashCode);
      expect(a.toString(), 'Vector2D(2.0, 3.0)');
    });
  });
}
