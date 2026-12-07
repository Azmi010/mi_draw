import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

void main() {
  group('Linear hit-testing', () {
    test('multi-point sharp line hits within tolerance and misses outside', () {
      final line = ExcalidrawLineElement(
        id: 'l1',
        x: 100,
        y: 100,
        strokeWidth: 2, // half = 1
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(100, 0),
          Point2D(100, 100),
        ],
      );

      // On first segment
      expect(distanceToLinearElement(line, const Point2D(150, 100)), 0);
      expect(hitTestLinearElement(line, const Point2D(150, 100)), isTrue);

      // 11 px away from vertical segment -> <= 10 + 1 = 11 -> hit
      expect(
        distanceToLinearElement(line, const Point2D(211, 150)),
        closeTo(11, 1e-6),
      );
      expect(
        hitTestLinearElement(line, const Point2D(211, 150), threshold: 10),
        isTrue,
      );

      // 12 px away -> miss
      expect(
        hitTestLinearElement(line, const Point2D(212, 150), threshold: 10),
        isFalse,
      );

      // Zoom = 2 -> tolerance = 10/2 + 1 = 6 -> 7 px away misses
      expect(
        hitTestLinearElement(
          line,
          const Point2D(207, 150),
          threshold: 10,
          zoom: 2,
        ),
        isFalse,
      );
    });

    test('curved line hits along curve and misses straight chord', () {
      final curved = ExcalidrawLineElement(
        id: 'l-curve',
        x: 0,
        y: 0,
        strokeWidth: 2,
        roundness: Roundness(type: 2),
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(100, -100),
          Point2D(200, 0),
        ],
      );

      // Control vertex (100, -100) is on the Catmull-Rom curve (within
      // curveClosestPoint's t-parameter tolerance of 1e-3).
      expect(
        distanceToLinearElement(curved, const Point2D(100, -100)),
        closeTo(0, 0.1),
      );
      expect(
        hitTestLinearElement(curved, const Point2D(100, -100), threshold: 2),
        isTrue,
      );

      // Midpoint of straight chord (0,0)-(100,-100) is (50,-50), which is
      // bowed outward by the curve; chord (100, -10) is far from curve.
      expect(
        hitTestLinearElement(curved, const Point2D(100, -10), threshold: 5),
        isFalse,
      );
    });

    test('elbow arrow uses orthogonal segments instead of curves', () {
      final elbow = ExcalidrawArrowElement(
        id: 'a-elbow',
        x: 0,
        y: 0,
        strokeWidth: 2,
        roundness: Roundness(type: 2),
        elbowed: true,
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(100, 0),
          Point2D(100, 100),
        ],
      );

      expect(distanceToLinearElement(elbow, const Point2D(50, 0)), 0);
      expect(
        hitTestLinearElement(elbow, const Point2D(50, 0), threshold: 0),
        isTrue,
      );
    });

    test('closed filled line hits interior, arrow never hits interior', () {
      final closedLine = ExcalidrawLineElement(
        id: 'l-poly',
        x: 0,
        y: 0,
        polygon: true,
        backgroundColor: '#a5d8ff',
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(100, 0),
          Point2D(100, 100),
          Point2D(0, 100),
          Point2D(0, 0),
        ],
      );
      final transparentClosed = closedLine.copyWith(
        backgroundColor: 'transparent',
      );
      final closedArrow = ExcalidrawArrowElement(
        id: 'a-closed',
        x: 0,
        y: 0,
        backgroundColor: '#a5d8ff',
        points: closedLine.points,
      );

      expect(isPointInLinearFill(closedLine, const Point2D(50, 50)), isTrue);
      expect(hitTestLinearElement(closedLine, const Point2D(50, 50)), isTrue);
      expect(
        hitTestLinearElement(transparentClosed, const Point2D(50, 50)),
        isFalse,
      );
      expect(isPointInLinearFill(closedArrow, const Point2D(50, 50)), isFalse);
      expect(hitTestLinearElement(closedArrow, const Point2D(50, 50)), isFalse);
    });

    test('rotated linear element and empty/single-point edge cases', () {
      final rotated = ExcalidrawLineElement(
        id: 'l-rot',
        x: 0,
        y: 0,
        angle: math.pi / 2,
        points: const <Point2D>[Point2D(0, 0), Point2D(100, 0)],
      );

      // Center of (0,0)-(100,0) is (50,0). Rotated 90 deg -> spans (50,-50)..(50,50).
      expect(
        distanceToLinearElement(rotated, const Point2D(50, 40)),
        closeTo(0, 1e-6),
      );
      expect(
        hitTestLinearElement(rotated, const Point2D(50, 40), threshold: 0),
        isTrue,
      );

      final empty = ExcalidrawLineElement(id: 'l-empty', x: 10, y: 20);
      expect(distanceToLinearElement(empty, const Point2D(13, 24)), 5);

      final single = ExcalidrawLineElement(
        id: 'l-single',
        x: 10,
        y: 20,
        points: const <Point2D>[Point2D(5, 5)],
      );
      expect(distanceToLinearElement(single, const Point2D(18, 29)), 5);
    });
  });

  group('Freedraw hit-testing', () {
    test('hits along stroke and misses far away', () {
      final freedraw = ExcalidrawFreedrawElement(
        id: 'f1',
        x: 50,
        y: 50,
        strokeWidth: 4,
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(40, 10),
          Point2D(80, 0),
          Point2D(120, 20),
        ],
      );

      expect(distanceToFreedrawElement(freedraw, const Point2D(90, 60)), 0);
      expect(hitTestFreedrawElement(freedraw, const Point2D(90, 60)), isTrue);
      expect(
        hitTestFreedrawElement(freedraw, const Point2D(90, 120), threshold: 10),
        isFalse,
      );
    });

    test('rotated and closed filled freedraw', () {
      final closed = ExcalidrawFreedrawElement(
        id: 'f-closed',
        x: 0,
        y: 0,
        backgroundColor: '#b2f2bb',
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(100, 0),
          Point2D(100, 100),
          Point2D(0, 100),
          Point2D(0, 0),
        ],
      );

      expect(isPointInFreedrawFill(closed, const Point2D(50, 50)), isTrue);
      expect(hitTestFreedrawElement(closed, const Point2D(50, 50)), isTrue);

      final rotated = ExcalidrawFreedrawElement(
        id: 'f-rot',
        x: 0,
        y: 0,
        angle: math.pi / 2,
        points: const <Point2D>[Point2D(0, 0), Point2D(100, 0)],
      );
      expect(
        distanceToFreedrawElement(rotated, const Point2D(50, -30)),
        closeTo(0, 1e-6),
      );
    });
  });

  group('Text hit-testing', () {
    test('hits anywhere inside bounding box and within threshold outside', () {
      final text = ExcalidrawTextElement(
        id: 't1',
        x: 100,
        y: 200,
        width: 120,
        height: 40,
        text: 'Hello',
      );

      expect(distanceToTextElement(text, const Point2D(160, 220)), 0);
      expect(isPointInTextElement(text, const Point2D(160, 220)), isTrue);
      expect(
        hitTestTextElement(text, const Point2D(160, 220), threshold: 0),
        isTrue,
      );

      // 8 px outside right edge (x = 228): hits at threshold 10, misses at zoom 2
      expect(distanceToTextElement(text, const Point2D(228, 220)), 8);
      expect(
        hitTestTextElement(text, const Point2D(228, 220), threshold: 10),
        isTrue,
      );
      expect(
        hitTestTextElement(
          text,
          const Point2D(228, 220),
          threshold: 10,
          zoom: 2,
        ),
        isFalse,
      );
    });

    test('rotated text transforms point into local box', () {
      final rotated = ExcalidrawTextElement(
        id: 't-rot',
        x: 0,
        y: 0,
        width: 100,
        height: 20,
        angle: math.pi / 2, // center (50, 10) -> spans x:[40,60], y:[-40,60]
        text: 'Rotated',
      );

      expect(
        hitTestTextElement(rotated, const Point2D(50, 50), threshold: 0),
        isTrue,
      );
      expect(
        hitTestTextElement(rotated, const Point2D(90, 10), threshold: 5),
        isFalse,
      );
    });
  });

  group('Unified hitTestElement and hitTestElements', () {
    test('dispatches across all element types and skips deleted/opaque', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 0,
        y: 0,
        width: 100,
        height: 100,
        backgroundColor: '#ffc9c9',
      );
      final line = ExcalidrawLineElement(
        id: 'l1',
        x: 0,
        y: 0,
        points: const <Point2D>[Point2D(0, 50), Point2D(100, 50)],
      );
      final text = ExcalidrawTextElement(
        id: 't1',
        x: 20,
        y: 20,
        width: 60,
        height: 20,
        text: 'Hi',
      );
      final deletedText = text.copyWith(id: 't-del', isDeleted: true);
      final opaque = ExcalidrawOpaqueElement.fromJson(<String, Object?>{
        'id': 'op1',
        'type': 'embeddable',
        'x': 0,
        'y': 0,
        'width': 100,
        'height': 100,
      });

      final elements = <ExcalidrawElement>[
        rect,
        line,
        text,
        deletedText,
        opaque,
      ];

      expect(hitTestElements(elements, const Point2D(50, 30))?.id, 't1');
      expect(hitTestElements(elements, const Point2D(5, 50))?.id, 'l1');
      expect(hitTestElements(elements, const Point2D(10, 10))?.id, 'r1');
      expect(hitTestElements(elements, const Point2D(500, 500)), isNull);
      expect(hitTestElement(opaque, const Point2D(50, 50)), isFalse);
      expect(
        () => distanceToElement(opaque, const Point2D(50, 50)),
        throwsArgumentError,
      );
    });
  });
}
