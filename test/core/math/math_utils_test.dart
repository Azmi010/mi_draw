import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('math_utils', () {
    test('almostEqual and almostZero respect epsilon', () {
      expect(almostEqual(1, 1 + 1e-7), isTrue);
      expect(almostEqual(1, 1 + 1e-5), isFalse);
      expect(almostEqual(1, 1 + 1e-4, 1e-3), isTrue);

      expect(almostZero(1e-7), isTrue);
      expect(almostZero(-1e-7), isTrue);
      expect(almostZero(1e-5), isFalse);
    });

    test('clampDouble clamps within [min, max]', () {
      expect(clampDouble(5, 0, 10), 5);
      expect(clampDouble(-2, 0, 10), 0);
      expect(clampDouble(15, 0, 10), 10);
    });

    test('lerpDouble interpolates and extrapolates linearly', () {
      expect(lerpDouble(10, 20, 0), 10);
      expect(lerpDouble(10, 20, 1), 20);
      expect(lerpDouble(10, 20, 0.25), 12.5);
      expect(lerpDouble(10, 20, -0.5), 5);
    });

    test('degreesToRadians and radiansToDegrees round-trip', () {
      expect(degreesToRadians(0), 0);
      expect(degreesToRadians(90), closeTo(math.pi / 2, defaultMathEpsilon));
      expect(degreesToRadians(180), closeTo(math.pi, defaultMathEpsilon));
      expect(degreesToRadians(-45), closeTo(-math.pi / 4, defaultMathEpsilon));
      expect(radiansToDegrees(math.pi), closeTo(180, defaultMathEpsilon));
      expect(
        radiansToDegrees(degreesToRadians(137.5)),
        closeTo(137.5, defaultMathEpsilon),
      );
    });

    test('normalizeAngle maps to [0, 2*pi)', () {
      expect(normalizeAngle(0), 0);
      expect(normalizeAngle(twoPi), closeTo(0, defaultMathEpsilon));
      expect(
        normalizeAngle(-math.pi / 2),
        closeTo(3 * math.pi / 2, defaultMathEpsilon),
      );
      expect(normalizeAngle(5 * math.pi), closeTo(math.pi, defaultMathEpsilon));
    });

    test('normalizeAngleSigned maps to [-pi, pi)', () {
      expect(normalizeAngleSigned(0), 0);
      expect(
        normalizeAngleSigned(math.pi),
        closeTo(-math.pi, defaultMathEpsilon),
      );
      expect(
        normalizeAngleSigned(3 * math.pi / 2),
        closeTo(-math.pi / 2, defaultMathEpsilon),
      );
      expect(
        normalizeAngleSigned(-3 * math.pi / 2),
        closeTo(math.pi / 2, defaultMathEpsilon),
      );
    });
  });
}
