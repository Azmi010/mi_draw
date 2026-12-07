import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

void main() {
  group('Transform handles (T2.12)', () {
    test('returns null for empty selection', () {
      expect(computeTransformHandles(const [], zoom: 1), isNull);
    });

    test('computes all 9 handles for normal size single element', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 100,
        height: 80,
      );

      final layout = computeTransformHandles([rect], zoom: 1)!;
      expect(layout.handles.length, 9);
      // Unrotated padding is 4 / zoom = 4
      expect(layout.handles[TransformHandleType.nw], const Point2D(96, 96));
      expect(layout.handles[TransformHandleType.n], const Point2D(150, 96));
      expect(layout.handles[TransformHandleType.ne], const Point2D(204, 96));
      expect(layout.handles[TransformHandleType.e], const Point2D(204, 140));
      expect(layout.handles[TransformHandleType.se], const Point2D(204, 184));
      expect(layout.handles[TransformHandleType.s], const Point2D(150, 184));
      expect(layout.handles[TransformHandleType.sw], const Point2D(96, 184));
      expect(layout.handles[TransformHandleType.w], const Point2D(96, 140));
      expect(
        layout.handles[TransformHandleType.rotation],
        const Point2D(150, 96 - defaultRotationHandleGap),
      );
    });

    test('omits edge handles on tiny screen-space elements', () {
      final tiny = ExcalidrawRectangleElement(
        id: 'tiny',
        x: 0,
        y: 0,
        width: 10,
        height: 10,
      );

      final layout = computeTransformHandles([tiny], zoom: 1)!;
      // Only 4 corners + rotation = 5 handles
      expect(layout.handles.length, 5);
      expect(layout.handles.containsKey(TransformHandleType.n), isFalse);
      expect(layout.handles.containsKey(TransformHandleType.e), isFalse);
    });

    test('rotates handles around center for rotated element', () {
      final rotated = ExcalidrawRectangleElement(
        id: 'rot',
        x: 0,
        y: 0,
        width: 100,
        height: 40,
        angle: math.pi / 2,
      );

      final layout = computeTransformHandles([rotated], zoom: 1)!;
      // Top-center unrotated is (50, -4) around center (50, 20).
      // Rotated +90 deg: dx=0, dy=-24 -> (50 - (-24), 20 + 0) = (74, 20).
      final n = layout.handles[TransformHandleType.n]!;
      expect(n.x, closeTo(74, 1e-6));
      expect(n.y, closeTo(20, 1e-6));
    });

    test('computes axis-aligned group handles for multi-selection', () {
      final r1 = ExcalidrawRectangleElement(
        id: 'r1',
        x: 0,
        y: 0,
        width: 50,
        height: 50,
      );
      final r2 = ExcalidrawRectangleElement(
        id: 'r2',
        x: 100,
        y: 100,
        width: 50,
        height: 50,
      );

      final layout = computeTransformHandles([r1, r2], zoom: 1)!;
      // Group bounds: 0..150 x 0..150, expanded by 6 -> -6..156
      expect(layout.angle, 0);
      expect(layout.handles[TransformHandleType.nw], const Point2D(-6, -6));
      expect(layout.handles[TransformHandleType.se], const Point2D(156, 156));
    });

    test('hitTestTransformHandles respects touch radius and picks closest', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 100,
        y: 100,
        width: 100,
        height: 100,
      );
      final layout = computeTransformHandles([rect], zoom: 1)!;

      // 18 px away from nw (96, 96): hits with 22px touch radius, misses 12px mouse.
      const nearNw = Point2D(96 - 18, 96);
      expect(
        hitTestTransformHandles(layout, nearNw, zoom: 1),
        TransformHandleType.nw,
      );
      expect(
        hitTestTransformHandles(
          layout,
          nearNw,
          zoom: 1,
          hitRadiusPx: defaultMouseHandleHitRadius,
        ),
        isNull,
      );

      // Rotation handle hit test
      final rot = layout.handles[TransformHandleType.rotation]!;
      expect(
        hitTestTransformHandles(
          layout,
          Point2D(rot.x + 10, rot.y - 10),
          zoom: 1,
        ),
        TransformHandleType.rotation,
      );
    });
  });
}
