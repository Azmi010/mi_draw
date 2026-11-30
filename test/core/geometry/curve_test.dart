import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('LineSegment', () {
    test('evaluates length, bounds, and point-to-segment distance', () {
      const seg = LineSegment(Point2D(0, 0), Point2D(10, 0));
      expect(seg.length, 10);
      expect(seg.lengthSquared, 100);
      expect(seg.evaluate(0.25), const Point2D(2.5, 0));
      expect(seg.bounds, const Bounds(0, 0, 10, 0));

      expect(seg.closestPointTo(const Point2D(4, 5)), const Point2D(4, 0));
      expect(seg.distanceToPoint(const Point2D(4, 5)), 5);

      // Clamped to endpoints
      expect(seg.closestPointTo(const Point2D(-3, 4)), const Point2D(0, 0));
      expect(seg.distanceToPoint(const Point2D(-3, 4)), 5);
      expect(seg.closestPointTo(const Point2D(13, 4)), const Point2D(10, 0));

      // Degenerate zero-length segment
      const zeroSeg = LineSegment(Point2D(2, 3), Point2D(2, 3));
      expect(zeroSeg.closestPointTo(const Point2D(5, 7)), const Point2D(2, 3));
      expect(zeroSeg.distanceToPoint(const Point2D(5, 7)), 5);
    });
  });

  group('CubicBezier', () {
    test('evaluate, derivative, and exactBounds', () {
      // Symmetric arch where y peaks at t = 0.5
      const curve = CubicBezier(
        Point2D(0, 0),
        Point2D(0, 100),
        Point2D(100, 100),
        Point2D(100, 0),
      );
      expect(curve.evaluate(0), const Point2D(0, 0));
      expect(curve.evaluate(1), const Point2D(100, 0));
      expect(curve.evaluate(0.5), const Point2D(50, 75));
      expect(curve.derivative(0), const Vector2D(0, 300));
      expect(curve.controlBounds, const Bounds(0, 0, 100, 100));
      expect(
        curve.exactBounds.almostEquals(const Bounds(0, 0, 100, 75)),
        isTrue,
      );

      // Degenerate cubic (k == 0 in y) where p0=0, p1=40, p2=40, p3=0
      // -> y(t) = 120 * t * (1 - t), max at t=0.5 is 30
      const quadLike = CubicBezier(
        Point2D(0, 0),
        Point2D(30, 40),
        Point2D(70, 40),
        Point2D(100, 0),
      );
      expect(
        quadLike.exactBounds.almostEquals(const Bounds(0, 0, 100, 30)),
        isTrue,
      );
    });

    test('quadraticBezierPoint evaluates accurately', () {
      expect(
        quadraticBezierPoint(
          const Point2D(0, 0),
          const Point2D(50, 100),
          const Point2D(100, 0),
          0.5,
        ),
        const Point2D(50, 50),
      );
    });
  });

  group('Excalidraw math curve parity', () {
    test('curveIntersectLineSegment when control points are the same', () {
      const c = CubicBezier(
        Point2D(100, 0),
        Point2D(100, 100),
        Point2D(100, 100),
        Point2D(0, 100),
      );
      const l = LineSegment(Point2D(0, 0), Point2D(200, 200));

      final hits = curveIntersectLineSegment(c, l);
      expect(hits, hasLength(1));
      expect(hits.first.almostEquals(const Point2D(87.5, 87.5), 1e-2), isTrue);
    });

    test('curveIntersectLineSegment when control points differ', () {
      const c = CubicBezier(
        Point2D(100, 0),
        Point2D(100, 60),
        Point2D(60, 100),
        Point2D(0, 100),
      );
      const l = LineSegment(Point2D(0, 0), Point2D(200, 200));

      final hits = curveIntersectLineSegment(c, l);
      expect(hits, hasLength(1));
      expect(hits.first.almostEquals(const Point2D(72.5, 72.5), 1e-2), isTrue);
    });

    test('curveIntersectLineSegment when curve is sliced at endpoint', () {
      const c = CubicBezier(
        Point2D(-50, -50),
        Point2D(10, -50),
        Point2D(10, 50),
        Point2D(50, 50),
      );
      const l = LineSegment(Point2D(0, 112.5), Point2D(90, 0));

      final hits = curveIntersectLineSegment(c, l);
      expect(hits, hasLength(1));
      expect(hits.first.almostEquals(const Point2D(50, 50), 1e-2), isTrue);
    });

    test('curveIntersectLineSegment where determinant is overly precise', () {
      const c = CubicBezier(
        Point2D(41.028864759926016, 12.226249068355052),
        Point2D(41.028864759926016, 33.55958240168839),
        Point2D(30.362198093259348, 44.22624906835505),
        Point2D(9.028864759926016, 44.22624906835505),
      );
      const l = LineSegment(
        Point2D(-82.30963544324186, -41.19949363038283),
        Point2D(188.2149592542487, 134.75505940984908),
      );

      final hits = curveIntersectLineSegment(c, l);
      expect(hits, hasLength(1));
      expect(hits.first.almostEquals(const Point2D(34.4, 34.71), 1e-2), isTrue);
    });

    test('curveClosestPoint and curvePointDistance match Excalidraw', () {
      const c = CubicBezier(
        Point2D(-50, -50),
        Point2D(10, -50),
        Point2D(10, 50),
        Point2D(50, 50),
      );
      const p = Point2D(0, 0);

      final closest = curveClosestPoint(c, p);
      expect(closest, isNotNull);
      expect(
        closest!.almostEquals(
          const Point2D(5.965462100367372, -3.04104878946646),
          1e-2,
        ),
        isTrue,
      );
      expect(curvePointDistance(c, p), closeTo(6.695873043213627, 1e-2));
    });
  });
}
