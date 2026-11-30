import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

List<Map<String, Object?>> _loadFixtureElements(String path) {
  final doc = jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;
  final elements = doc['elements']! as List<Object?>;
  return elements.cast<Map<String, Object?>>();
}

void main() {
  group('Linear elements (line and arrow)', () {
    test('parses and serializes all elements in 07_lines_multi_point', () {
      final rawElements = _loadFixtureElements(
        'test/fixtures/07_lines_multi_point.excalidraw',
      );
      expect(rawElements, isNotEmpty);

      for (final raw in rawElements) {
        final parsed = ExcalidrawElement.fromJson(raw);
        expect(parsed, isA<ExcalidrawLineElement>());
        expect(parsed.toJson(), raw);
        expect(ExcalidrawLineElement.fromJson(parsed.toJson()), parsed);
      }
    });

    test('parses and serializes all elements in 08_arrows_arrowheads', () {
      final rawElements = _loadFixtureElements(
        'test/fixtures/08_arrows_arrowheads.excalidraw',
      );
      expect(rawElements, isNotEmpty);

      for (final raw in rawElements) {
        final parsed = ExcalidrawElement.fromJson(raw);
        expect(parsed, isA<ExcalidrawArrowElement>());
        expect(parsed.toJson(), raw);
        expect(ExcalidrawArrowElement.fromJson(parsed.toJson()), parsed);
      }
    });

    test('parses bound arrows in 09_arrows_bound_simple', () {
      final rawElements = _loadFixtureElements(
        'test/fixtures/09_arrows_bound_simple.excalidraw',
      );
      final arrows = <ExcalidrawArrowElement>[];

      for (final raw in rawElements) {
        final parsed = ExcalidrawElement.fromJson(raw);
        if (parsed is ExcalidrawArrowElement) {
          arrows.add(parsed);
        }
        expect(parsed.toJson(), raw);
      }

      expect(arrows, hasLength(2));
      expect(arrows.first.startBinding?.elementId, 'box-a');
      expect(arrows.first.startBinding?.gap, 6);
      expect(arrows.first.endBinding?.elementId, 'box-b');
      expect(arrows.first.isElbowed, isFalse);
    });

    test('parses elbow arrow and fixedSegments in 10_arrows_elbow_bound', () {
      final rawElements = _loadFixtureElements(
        'test/fixtures/10_arrows_elbow_bound.excalidraw',
      );
      final elbow = ExcalidrawElement.fromJson(
        rawElements.last,
      ) as ExcalidrawArrowElement;

      expect(elbow.isElbowed, isTrue);
      expect(elbow.startBinding?.fixedPoint, const Point2D(1, 0.5));
      expect(elbow.endBinding?.fixedPoint, const Point2D(0, 0.5));
      expect(elbow.fixedSegments, hasLength(1));
      expect(elbow.fixedSegments!.first.index, 2);
      expect(elbow.fixedSegments!.first.start, const Point2D(55, 0));
      expect(elbow.fixedSegments!.first.end, const Point2D(55, 145));
      expect(elbow.toJson(), rawElements.last);
    });

    test(
      'preserves unknown arrowhead strings and explicit null endArrowhead',
      () {
        final arrow = ExcalidrawArrowElement.fromJson(<String, Object?>{
          'id': 'arr-custom',
          'type': 'arrow',
          'points': <Object?>[
            <Object?>[0, 0],
            <Object?>[10, 10],
          ],
          'startArrowhead': 'future_head',
          'endArrowhead': null,
        });

        expect(arrow.startArrowhead, Arrowhead.unknown);
        expect(arrow.rawStartArrowhead, 'future_head');
        expect(arrow.endArrowhead, isNull);
        expect(arrow.toJson()['startArrowhead'], 'future_head');
        expect(arrow.toJson()['endArrowhead'], isNull);

        final defaulted = ExcalidrawArrowElement.fromJson(<String, Object?>{
          'id': 'arr-default',
          'type': 'arrow',
          'points': <Object?>[
            <Object?>[0, 0],
            <Object?>[10, 10],
          ],
        });
        expect(defaulted.endArrowhead, Arrowhead.arrow);
      },
    );

    test('copyWith updates linear fields and clears nullable fields', () {
      final line = ExcalidrawLineElement(
        id: 'l1',
        points: const <Point2D>[Point2D(0, 0), Point2D(20, 20)],
        polygon: true,
        startArrowhead: Arrowhead.dot,
      );
      final updatedLine = line.copyWith(
        polygon: null,
        startArrowhead: null,
        points: const <Point2D>[Point2D(0, 0), Point2D(40, 0)],
      );

      expect(updatedLine.polygon, isNull);
      expect(updatedLine.startArrowhead, isNull);
      expect(updatedLine.points, const <Point2D>[
        Point2D(0, 0),
        Point2D(40, 0),
      ]);

      final arrow = ExcalidrawArrowElement(
        id: 'a1',
        elbowed: true,
        startBinding: PointBinding(elementId: 'r1'),
        fixedSegments: <FixedSegment>[
          FixedSegment(
            index: 1,
            start: const Point2D(0, 0),
            end: const Point2D(10, 0),
          ),
        ],
      );
      final updatedArrow = arrow.copyWith(
        startBinding: null,
        fixedSegments: null,
        elbowed: false,
      );

      expect(updatedArrow.startBinding, isNull);
      expect(updatedArrow.fixedSegments, isNull);
      expect(updatedArrow.isElbowed, isFalse);
    });
  });
}
