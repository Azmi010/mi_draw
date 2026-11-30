import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('Matrix2D', () {
    test('identity leaves points and vectors unchanged', () {
      const p = Point2D(7, -3);
      const v = Vector2D(7, -3);
      expect(Matrix2D.identity.transformPoint(p), p);
      expect(Matrix2D.identity.transformVector(v), v);
      expect(Matrix2D.identity.determinant, 1);
      expect(Matrix2D.identity.isInvertible, isTrue);
      expect(Matrix2D.identity.inverse(), Matrix2D.identity);
    });

    test('translation transforms points but not vectors', () {
      final m = Matrix2D.translation(10, -5);
      expect(m.transformPoint(const Point2D(2, 3)), const Point2D(12, -2));
      expect(m.transformVector(const Vector2D(2, 3)), const Vector2D(2, 3));
    });

    test('scaling scales points and vectors', () {
      final uniform = Matrix2D.scaling(3);
      expect(uniform.transformPoint(const Point2D(2, 4)), const Point2D(6, 12));

      final nonUniform = Matrix2D.scaling(2, -3);
      expect(
        nonUniform.transformPoint(const Point2D(4, 5)),
        const Point2D(8, -15),
      );
      expect(
        nonUniform.transformVector(const Vector2D(4, 5)),
        const Vector2D(8, -15),
      );
    });

    test(
      'rotation around origin and custom center matches pointRotateRadians',
      () {
        const p = Point2D(20, 10);
        const center = Point2D(10, 10);
        const angle = math.pi / 3;

        final mOrigin = Matrix2D.rotation(angle);
        expect(
          mOrigin
              .transformPoint(p)
              .almostEquals(pointRotateRadians(p, const Point2D(0, 0), angle)),
          isTrue,
        );

        final mCenter = Matrix2D.rotation(angle, center: center);
        expect(
          mCenter
              .transformPoint(p)
              .almostEquals(pointRotateRadians(p, center, angle)),
          isTrue,
        );

        expect(Matrix2D.rotation(0, center: center), Matrix2D.identity);
      },
    );

    test('matrix composition applies right-hand matrix first', () {
      final translate = Matrix2D.translation(10, 0);
      final rotate = Matrix2D.rotation(math.pi / 2);

      // (rotate * translate)(p) == rotate(translate(p))
      final composed = rotate * translate;
      const p = Point2D(5, 0);
      // translate(5, 0) = (15, 0); rotate 90 deg = (0, 15)
      expect(
        composed.transformPoint(p).almostEquals(const Point2D(0, 15)),
        isTrue,
      );

      // Fluent post-multiplication helpers
      final chained = Matrix2D.identity.rotated(math.pi / 2).translated(10, 0);
      expect(chained.almostEquals(composed), isTrue);
    });

    test('inverse undoes transformation and handles singular matrices', () {
      final m = Matrix2D.identity
          .translated(12, -8)
          .rotated(0.75, center: const Point2D(4, 5))
          .scaled(2.5, 0.5);

      final inv = m.inverse();
      expect((m * inv).almostEquals(Matrix2D.identity), isTrue);
      expect((inv * m).almostEquals(Matrix2D.identity), isTrue);

      const p = Point2D(-3.5, 19.25);
      final transformed = m.transformPoint(p);
      expect(inv.transformPoint(transformed).almostEquals(p), isTrue);

      final singular = Matrix2D.scaling(0, 2);
      expect(singular.isInvertible, isFalse);
      expect(singular.tryInverse(), isNull);
      expect(singular.inverse, throwsStateError);
    });

    test('skew and transformPoints', () {
      final skew = Matrix2D.skew(math.pi / 4, 0);
      final pts = skew.transformPoints(const <Point2D>[
        Point2D(0, 0),
        Point2D(1, 2),
      ]);
      expect(pts[0].almostEquals(const Point2D(0, 0)), isTrue);
      expect(pts[1].almostEquals(const Point2D(3, 2)), isTrue);
    });
  });
}
