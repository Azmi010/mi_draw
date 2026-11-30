import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('Opaque elements (embeddable, iframe, magicframe, unknown)', () {
    test('round-trips 22_unrendered_embeddable_iframe_magicframe fixture', () {
      final rawDoc = File(
        'test/fixtures/22_unrendered_embeddable_iframe_magicframe.excalidraw',
      ).readAsStringSync();
      final doc = jsonDecode(rawDoc) as Map<String, Object?>;
      final elements = (doc['elements']! as List<Object?>)
          .cast<Map<String, Object?>>();

      final parsed = elements.map(ExcalidrawElement.fromJson).toList();
      expect(parsed[0], isA<ExcalidrawRectangleElement>());
      expect(parsed[0].isRenderable, isTrue);

      for (var i = 1; i < parsed.length; i++) {
        expect(parsed[i], isA<ExcalidrawOpaqueElement>());
        expect(parsed[i].isRenderable, isFalse);
        expect(parsed[i].toJson(), elements[i]);
      }

      expect(parsed[1].type, ExcalidrawElementType.embeddable);
      expect(parsed[2].type, ExcalidrawElementType.iframe);
      expect(parsed[3].type, ExcalidrawElementType.magicframe);
      expect(parsed[3].unknownProperties['name'], 'Magic Wireframe');
    });

    test(
      'preserves minimal future element schema without injecting extra keys',
      () {
        final futureJson = <String, Object?>{
          'id': 'future-v9',
          'type': 'future_diagram_node',
          'x': 120,
          'y': 240,
          'payload': <String, Object?>{
            'ports': <Object?>['in', 'out'],
            'version': 9,
          },
        };

        final element = ExcalidrawElement.fromJson(futureJson);
        expect(element, isA<ExcalidrawOpaqueElement>());
        expect(element.type, ExcalidrawElementType.unknown);
        expect(element.rawType, 'future_diagram_node');
        expect(element.isRenderable, isFalse);

        final roundTripped = element.toJson();
        expect(roundTripped, futureJson);
        expect(roundTripped.keys, orderedEquals(futureJson.keys));
      },
    );

    test('copyWith updates rawJson and enforces immutability', () {
      final element = ExcalidrawOpaqueElement.fromJson(<String, Object?>{
        'id': 'emb-1',
        'type': 'embeddable',
        'x': 10,
        'y': 20,
        'customData': <String, Object?>{'tag': 'v1'},
      });

      expect(() => element.rawJson['x'] = 99, throwsUnsupportedError);

      final updated = element.copyWith(
        x: 50,
        isDeleted: true,
        version: 2,
        customData: null,
      );
      expect(updated.x, 50);
      expect(updated.isDeleted, isTrue);
      expect(updated.version, 2);
      expect(updated.customData, isNull);
      expect(updated.toJson()['x'], 50);
      expect(updated.toJson()['isDeleted'], isTrue);
      expect(updated.toJson().containsKey('customData'), isFalse);
    });
  });
}
