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
  group('Shape elements (rectangle, ellipse, diamond)', () {
    test('parses and serializes all elements in 02_rectangles_basic', () {
      final rawElements = _loadFixtureElements(
        'test/fixtures/02_rectangles_basic.excalidraw',
      );
      expect(rawElements, isNotEmpty);

      for (final raw in rawElements) {
        final parsed = ExcalidrawElement.fromJson(raw);
        expect(parsed, isA<ExcalidrawRectangleElement>());
        expect(parsed.type, ExcalidrawElementType.rectangle);
        expect(parsed.toJson(), raw);
        expect(ExcalidrawRectangleElement.fromJson(parsed.toJson()), parsed);
      }
    });

    test('parses and serializes all elements in 03_ellipses_basic', () {
      final rawElements = _loadFixtureElements(
        'test/fixtures/03_ellipses_basic.excalidraw',
      );
      expect(rawElements, isNotEmpty);

      for (final raw in rawElements) {
        final parsed = ExcalidrawElement.fromJson(raw);
        expect(parsed, isA<ExcalidrawEllipseElement>());
        expect(parsed.type, ExcalidrawElementType.ellipse);
        expect(parsed.toJson(), raw);
        expect(ExcalidrawEllipseElement.fromJson(parsed.toJson()), parsed);
      }
    });

    test('parses and serializes all elements in 04_diamonds_basic', () {
      final rawElements = _loadFixtureElements(
        'test/fixtures/04_diamonds_basic.excalidraw',
      );
      expect(rawElements, isNotEmpty);

      for (final raw in rawElements) {
        final parsed = ExcalidrawElement.fromJson(raw);
        expect(parsed, isA<ExcalidrawDiamondElement>());
        expect(parsed.type, ExcalidrawElementType.diamond);
        expect(parsed.toJson(), raw);
        expect(ExcalidrawDiamondElement.fromJson(parsed.toJson()), parsed);
      }
    });

    test('parses mixed shape fixtures with fills, strokes, and roughness', () {
      final paths = <String>[
        'test/fixtures/05_fills_all_styles.excalidraw',
        'test/fixtures/06_strokes_and_roughness.excalidraw',
      ];
      for (final path in paths) {
        for (final raw in _loadFixtureElements(path)) {
          final parsed = ExcalidrawElement.fromJson(raw);
          final type = raw['type'];
          if (type == 'rectangle' || type == 'ellipse' || type == 'diamond') {
            expect(
              parsed,
              anyOf(
                isA<ExcalidrawRectangleElement>(),
                isA<ExcalidrawEllipseElement>(),
                isA<ExcalidrawDiamondElement>(),
              ),
            );
          }
          expect(parsed.toJson(), raw);
        }
      }
    });

    test('copyWith preserves concrete subtype and updates fields', () {
      final rect = ExcalidrawRectangleElement(id: 'r1', width: 100, height: 50);
      final ellipse = ExcalidrawEllipseElement(id: 'e1', width: 80, height: 80);
      final diamond = ExcalidrawDiamondElement(id: 'd1', width: 90, height: 90);

      final rect2 = rect.copyWith(width: 200, frameId: null);
      final ellipse2 = ellipse.copyWith(angle: 0.5);
      final diamond2 = diamond.copyWith(roughness: 2);

      expect(rect2, isA<ExcalidrawRectangleElement>());
      expect(rect2.width, 200);
      expect(ellipse2, isA<ExcalidrawEllipseElement>());
      expect(ellipse2.angle, 0.5);
      expect(diamond2, isA<ExcalidrawDiamondElement>());
      expect(diamond2.roughness, 2);
    });
  });
}
