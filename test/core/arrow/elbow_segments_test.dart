import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('T3.05 Elbow arrow fixed segments & manual editing', () {
    test(
      'getElbowSegmentHandles and hitTestElbowSegmentHandle locate midpoints',
      () {
        final arrow = ExcalidrawArrowElement(
          id: 'eb-1',
          x: 100,
          y: 100,
          width: 100,
          height: 80,
          elbowed: true,
          points: const <Point2D>[
            Point2D(0, 0),
            Point2D(100, 0),
            Point2D(100, 80),
          ],
          fixedSegments: <FixedSegment>[
            FixedSegment(
              index: 1,
              start: const Point2D(0, 0),
              end: const Point2D(100, 0),
            ),
          ],
        );

        final handles = getElbowSegmentHandles(arrow);
        expect(handles.length, 2);
        expect(handles[0].isHorizontal, isTrue);
        expect(handles[0].isFixed, isTrue);
        expect(handles[0].midpoint, const Point2D(150, 100));
        expect(handles[1].isHorizontal, isFalse);
        expect(handles[1].isFixed, isFalse);
        expect(handles[1].midpoint, const Point2D(200, 140));

        expect(
          hitTestElbowSegmentHandle(
            arrow,
            const Point2D(152, 103),
          )?.segmentIndex,
          1,
        );
        expect(
          hitTestElbowSegmentHandle(
            arrow,
            const Point2D(200, 138),
          )?.segmentIndex,
          2,
        );
        expect(hitTestElbowSegmentHandle(arrow, const Point2D(0, 0)), isNull);
      },
    );

    test('middle segment drag pins segment in fixedSegments orthogonally', () {
      final src = ExcalidrawRectangleElement(
        id: 'src',
        x: 0,
        y: 0,
        width: 100,
        height: 80,
        boundElements: <BoundElement>[BoundElement(id: 'eb', type: 'arrow')],
      );
      final dst = ExcalidrawRectangleElement(
        id: 'dst',
        x: 240,
        y: 120,
        width: 100,
        height: 80,
        boundElements: <BoundElement>[BoundElement(id: 'eb', type: 'arrow')],
      );
      final arrow = ExcalidrawArrowElement(
        id: 'eb',
        x: 105,
        y: 40,
        width: 130,
        height: 120,
        elbowed: true,
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(65, 0),
          Point2D(65, 120),
          Point2D(130, 120),
        ],
        startBinding: PointBinding(
          elementId: 'src',
          fixedPoint: const Point2D(1.05, 0.5001),
        ),
        endBinding: PointBinding(
          elementId: 'dst',
          fixedPoint: const Point2D(-0.05, 0.5001),
        ),
      );

      final moved = moveElbowSegment(
        arrow,
        2, // vertical middle segment at x = 170
        const Point2D(200, 100),
        <String, ExcalidrawElement>{'src': src, 'dst': dst},
      );
      expect(moved.fixedSegments, isNotNull);
      expect(moved.fixedSegments!.length, 1);
      expect(moved.fixedSegments!.first.index, 2);
      // Moved vertical segment should now sit at scene x = 200.
      expect(moved.x + moved.points[1].x, closeTo(200, 1e-6));
      expect(moved.x + moved.points[2].x, closeTo(200, 1e-6));
    });

    test('dragging first bound segment inserts orthogonal dogleg', () {
      final src = ExcalidrawRectangleElement(
        id: 'src',
        x: 0,
        y: 0,
        width: 100,
        height: 80,
        boundElements: <BoundElement>[BoundElement(id: 'eb', type: 'arrow')],
      );
      final arrow = ExcalidrawArrowElement(
        id: 'eb',
        x: 105,
        y: 40,
        width: 160,
        elbowed: true,
        points: const <Point2D>[Point2D(0, 0), Point2D(160, 0)],
        startBinding: PointBinding(
          elementId: 'src',
          fixedPoint: const Point2D(1.05, 0.5001),
        ),
      );

      final moved = moveElbowSegment(
        arrow,
        1,
        const Point2D(150, 90),
        <String, ExcalidrawElement>{'src': src},
      );
      expect(moved.points.length, greaterThan(2));
      expect(moved.fixedSegments, isNotEmpty);
      expect(moved.startIsSpecial, isFalse);
      expect(moved.points.first, const Point2D(0, 0));
    });

    test(
      'bound shape move toggles startIsSpecial while keeping fixed segment',
      () {
        final src = ExcalidrawRectangleElement(
          id: 'src',
          x: 0,
          y: 0,
          width: 100,
          height: 80,
          boundElements: <BoundElement>[BoundElement(id: 'eb', type: 'arrow')],
        );
        final dst = ExcalidrawRectangleElement(
          id: 'dst',
          x: 240,
          y: 120,
          width: 100,
          height: 80,
          boundElements: <BoundElement>[BoundElement(id: 'eb', type: 'arrow')],
        );
        // 3-segment arrow exiting src horizontally, then vertical fixed segment 2.
        final arrow = ExcalidrawArrowElement(
          id: 'eb',
          x: 105,
          y: 40,
          width: 130,
          height: 120,
          elbowed: true,
          points: const <Point2D>[
            Point2D(0, 0),
            Point2D(65, 0),
            Point2D(65, 120),
            Point2D(130, 120),
          ],
          fixedSegments: <FixedSegment>[
            FixedSegment(
              index: 2,
              start: const Point2D(65, 0),
              end: const Point2D(65, 120),
            ),
          ],
          startBinding: PointBinding(
            elementId: 'src',
            fixedPoint: const Point2D(
              0.5001,
              1.0625,
            ), // exiting DOWN (vertical)
          ),
          endBinding: PointBinding(
            elementId: 'dst',
            fixedPoint: const Point2D(-0.05, 0.5001),
          ),
        );

        final updated = updateElbowArrowPoints(
          arrow,
          <String, ExcalidrawElement>{'src': src, 'dst': dst},
          newStartBinding: arrow.startBinding,
          updateStartBinding: true,
        );
        expect(updated.startIsSpecial, isTrue);
        expect(updated.fixedSegments, isNotNull);
        // Fixed segment index shifted from 2 -> 3 due to inserted dogleg.
        expect(updated.fixedSegments!.first.index, 3);
      },
    );

    test('releaseElbowFixedSegment releases pinned segment and re-routes', () {
      final src = ExcalidrawRectangleElement(
        id: 'src',
        x: 0,
        y: 0,
        width: 100,
        height: 80,
      );
      final dst = ExcalidrawRectangleElement(
        id: 'dst',
        x: 240,
        y: 120,
        width: 100,
        height: 80,
      );
      final arrow = ExcalidrawArrowElement(
        id: 'eb',
        x: 105,
        y: 40,
        width: 130,
        height: 120,
        elbowed: true,
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(65, 0),
          Point2D(65, 120),
          Point2D(130, 120),
        ],
        fixedSegments: <FixedSegment>[
          FixedSegment(
            index: 2,
            start: const Point2D(65, 0),
            end: const Point2D(65, 120),
          ),
        ],
        startBinding: PointBinding(
          elementId: 'src',
          fixedPoint: const Point2D(1.05, 0.5001),
        ),
        endBinding: PointBinding(
          elementId: 'dst',
          fixedPoint: const Point2D(-0.05, 0.5001),
        ),
      );

      final released = releaseElbowFixedSegment(
        arrow,
        2,
        <String, ExcalidrawElement>{'src': src, 'dst': dst},
      );
      expect(released.fixedSegments, isNull);
      expect(released.startIsSpecial, isFalse);
      expect(released.endIsSpecial, isFalse);
      expect(released.points.length, greaterThanOrEqualTo(2));
    });

    test('round-trips fixedSegments, startIsSpecial, and endIsSpecial', () {
      final arrow = ExcalidrawArrowElement(
        id: 'eb-rt',
        x: 10,
        y: 20,
        width: 120,
        height: 80,
        elbowed: true,
        startIsSpecial: true,
        endIsSpecial: false,
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(60, 0),
          Point2D(60, 80),
          Point2D(120, 80),
        ],
        fixedSegments: <FixedSegment>[
          FixedSegment(
            index: 2,
            start: const Point2D(60, 0),
            end: const Point2D(60, 80),
          ),
        ],
      );
      final scene = Scene(elements: <ExcalidrawElement>[arrow]);
      final json = scene.toJsonString();
      final parsed = Scene.fromJsonString(json);
      final restored = parsed.elements.single as ExcalidrawArrowElement;

      expect(restored.elbowed, isTrue);
      expect(restored.startIsSpecial, isTrue);
      expect(restored.endIsSpecial, isFalse);
      expect(restored.fixedSegments?.length, 1);
      expect(restored.fixedSegments!.first.index, 2);
      expect(restored.fixedSegments!.first.start, const Point2D(60, 0));
      expect(restored.fixedSegments!.first.end, const Point2D(60, 80));
    });

    testWidgets('ElbowSegmentOverlay renders without errors', (tester) async {
      final arrow = ExcalidrawArrowElement(
        id: 'eb-ui',
        x: 50,
        y: 50,
        width: 120,
        height: 80,
        elbowed: true,
        points: const <Point2D>[
          Point2D(0, 0),
          Point2D(60, 0),
          Point2D(60, 80),
          Point2D(120, 80),
        ],
        fixedSegments: <FixedSegment>[
          FixedSegment(
            index: 2,
            start: const Point2D(60, 0),
            end: const Point2D(60, 80),
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: ElbowSegmentOverlay(
                arrow: arrow,
                viewport: const SceneViewport(),
                activeSegmentIndex: 2,
              ),
            ),
          ),
        ),
      );
      expect(find.byType(ElbowSegmentOverlay), findsOneWidget);
    });
  });
}
