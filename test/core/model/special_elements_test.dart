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
  group('Special elements (freedraw, text, image, frame)', () {
    test('parses and serializes freedraw fixtures', () {
      for (final path in <String>[
        'test/fixtures/11_freedraw_simulated_pressure.excalidraw',
        'test/fixtures/12_freedraw_real_pressure.excalidraw',
      ]) {
        for (final raw in _loadFixtureElements(path)) {
          final parsed = ExcalidrawElement.fromJson(raw);
          expect(parsed, isA<ExcalidrawFreedrawElement>());
          expect(parsed.toJson(), raw);
          expect(ExcalidrawFreedrawElement.fromJson(parsed.toJson()), parsed);
        }
      }
    });

    test('parses and serializes text fixtures', () {
      for (final path in <String>[
        'test/fixtures/13_text_fonts_and_align.excalidraw',
        'test/fixtures/14_text_wrapping_and_cjk.excalidraw',
        'test/fixtures/15_text_containers_and_arrow_labels.excalidraw',
      ]) {
        for (final raw in _loadFixtureElements(path)) {
          final parsed = ExcalidrawElement.fromJson(raw);
          if (raw['type'] == 'text') {
            expect(parsed, isA<ExcalidrawTextElement>());
            expect(ExcalidrawTextElement.fromJson(parsed.toJson()), parsed);
          }
          expect(parsed.toJson(), raw);
        }
      }
    });

    test('parses and serializes image fixture including crop metadata', () {
      final rawElements = _loadFixtureElements(
        'test/fixtures/16_images_embedded_png_svg.excalidraw',
      );
      expect(rawElements, hasLength(2));

      final png =
          ExcalidrawElement.fromJson(rawElements[0]) as ExcalidrawImageElement;
      expect(png.fileId, 'file-png-1');
      expect(png.status, ImageStatus.saved);
      expect(png.scale, <double>[1, 1]);
      expect(png.crop, isNull);
      expect(png.toJson(), rawElements[0]);

      final svg =
          ExcalidrawElement.fromJson(rawElements[1]) as ExcalidrawImageElement;
      expect(svg.fileId, 'file-svg-1');
      expect(svg.crop, isNotNull);
      expect(svg.crop!.naturalWidth, 32);
      expect(svg.crop!.naturalHeight, 32);
      expect(svg.toJson(), rawElements[1]);
      expect(ExcalidrawImageElement.fromJson(svg.toJson()), svg);
    });

    test('parses and serializes frame fixture', () {
      final rawElements = _loadFixtureElements(
        'test/fixtures/17_frames_and_clipping.excalidraw',
      );
      final frame = ExcalidrawElement.fromJson(
        rawElements.first,
      ) as ExcalidrawFrameElement;

      expect(frame.name, 'Frame Alpha');
      expect(frame.toJson(), rawElements.first);
      expect(ExcalidrawFrameElement.fromJson(frame.toJson()), frame);

      for (final raw in rawElements) {
        final parsed = ExcalidrawElement.fromJson(raw);
        expect(parsed.toJson(), raw);
      }
    });

    test('enforces immutability and supports copyWith nullable clearing', () {
      final freedraw = ExcalidrawFreedrawElement(
        id: 'fd-1',
        points: const <Point2D>[Point2D(0, 0), Point2D(5, 5)],
        pressures: const <double>[0.2, 0.8],
        lastCommittedPoint: const Point2D(5, 5),
      );
      expect(
        () => freedraw.points.add(const Point2D(1, 1)),
        throwsUnsupportedError,
      );
      expect(() => freedraw.pressures.add(0.5), throwsUnsupportedError);
      expect(
        freedraw.copyWith(lastCommittedPoint: null).lastCommittedPoint,
        isNull,
      );

      final text = ExcalidrawTextElement(
        id: 'tx-1',
        text: 'Hello',
        containerId: 'box-1',
      );
      expect(text.originalText, 'Hello');
      expect(text.copyWith(containerId: null).containerId, isNull);

      final image = ExcalidrawImageElement(
        id: 'im-1',
        fileId: 'f1',
        crop: ImageCrop(
          x: 0,
          y: 0,
          width: 10,
          height: 10,
          naturalWidth: 20,
          naturalHeight: 20,
          unknownProperties: const <String, Object?>{'extra': 1},
        ),
      );
      expect(() => image.scale.add(2), throwsUnsupportedError);
      final clearedImage = image.copyWith(fileId: null, crop: null);
      expect(clearedImage.fileId, isNull);
      expect(clearedImage.crop, isNull);

      final frame = ExcalidrawFrameElement(id: 'fr-1', name: 'Main');
      expect(frame.copyWith(name: null).name, isNull);
    });
  });
}
