import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('Scene JSON parsing and serialization', () {
    test('round-trips a simple scene through JSON string', () {
      final scene = Scene(
        elements: <ExcalidrawElement>[
          ExcalidrawRectangleElement(
            id: 'r1',
            x: 10,
            y: 20,
            width: 100,
            height: 60,
          ),
          ExcalidrawTextElement(id: 't1', text: 'Hello', x: 30, y: 40),
        ],
        appState: AppState(theme: ExcalidrawTheme.dark),
        unknownProperties: const <String, Object?>{'customDocMeta': 42},
      );

      final encoded = scene.toJsonString(pretty: true);
      final decoded = Scene.fromJsonString(encoded);

      expect(decoded, scene);
      expect(decoded.hashCode, scene.hashCode);
      expect(decoded.unknownProperties['customDocMeta'], 42);
    });

    test('tolerates missing, null, and invalid container fields', () {
      final scene = Scene.fromJson(<String, Object?>{
        'type': null,
        'version': 'bad',
        'elements': <Object?>[
          'not-a-map',
          <String, Object?>{'id': 'rect-1', 'type': 'rectangle'},
        ],
        'appState': null,
        'files': 'not-a-map',
      });

      expect(scene.type, 'excalidraw');
      expect(scene.version, 2);
      expect(scene.elements, hasLength(1));
      expect(scene.elements.first, isA<ExcalidrawRectangleElement>());
      expect(scene.appState, AppState());
      expect(scene.files.isEmpty, isTrue);

      expect(() => Scene.fromJsonString('[1, 2, 3]'), throwsFormatException);
    });

    test('filters activeElements and renderableElements correctly', () {
      final scene = Scene(
        elements: <ExcalidrawElement>[
          ExcalidrawRectangleElement(id: 'r1'),
          ExcalidrawRectangleElement(id: 'r2', isDeleted: true),
          ExcalidrawOpaqueElement.fromJson(const <String, Object?>{
            'id': 'emb-1',
            'type': 'embeddable',
          }),
        ],
      );

      expect(scene.elements, hasLength(3));
      expect(scene.activeElements.map((e) => e.id), <String>['r1', 'emb-1']);
      expect(scene.renderableElements.map((e) => e.id), <String>['r1']);
    });

    test('round-trips representative fixture documents', () {
      const fixturePaths = <String>[
        'test/fixtures/01_empty_scene.excalidraw',
        'test/fixtures/02_rectangles_basic.excalidraw',
        'test/fixtures/16_images_embedded_png_svg.excalidraw',
        'test/fixtures/21_links_and_custom_data.excalidraw',
        'test/fixtures/22_unrendered_embeddable_iframe_magicframe.excalidraw',
      ];

      for (final path in fixturePaths) {
        final raw = File(path).readAsStringSync();
        final first = Scene.fromJsonString(raw);
        final second = Scene.fromJsonString(first.toJsonString());
        expect(second, first, reason: 'Failed round-trip for $path');
      }
    });
  });
}
