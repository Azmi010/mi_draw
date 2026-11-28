import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('Element enums', () {
    test('ExcalidrawElementType maps known and unknown values', () {
      expect(
        ExcalidrawElementType.fromJson('rectangle'),
        ExcalidrawElementType.rectangle,
      );
      expect(
        ExcalidrawElementType.fromJson('magicframe'),
        ExcalidrawElementType.magicframe,
      );
      expect(
        ExcalidrawElementType.fromJson('embeddable'),
        ExcalidrawElementType.embeddable,
      );
      expect(
        ExcalidrawElementType.fromJson('future_widget_v9'),
        ExcalidrawElementType.unknown,
      );
      expect(
        ExcalidrawElementType.fromJson(null),
        ExcalidrawElementType.unknown,
      );
    });

    test('FillStyle and StrokeStyle parse with expected fallbacks', () {
      expect(FillStyle.fromJson('cross-hatch'), FillStyle.crossHatch);
      expect(FillStyle.fromJson('zigzag'), FillStyle.zigzag);
      expect(FillStyle.fromJson('invalid'), FillStyle.solid);

      expect(StrokeStyle.fromJson('dashed'), StrokeStyle.dashed);
      expect(StrokeStyle.fromJson('dotted'), StrokeStyle.dotted);
      expect(StrokeStyle.fromJson('invalid'), StrokeStyle.solid);
    });

    test('RoundnessType and BoundElementType map all values', () {
      expect(RoundnessType.fromJson(1), RoundnessType.legacy);
      expect(RoundnessType.fromJson(2), RoundnessType.proportionalRadius);
      expect(RoundnessType.fromJson(3), RoundnessType.adaptiveRadius);
      expect(RoundnessType.fromJson(99), isNull);

      expect(BoundElementType.fromJson('arrow'), BoundElementType.arrow);
      expect(BoundElementType.fromJson('text'), BoundElementType.text);
      expect(BoundElementType.fromJson('other'), BoundElementType.unknown);
    });
  });

  group('Value objects', () {
    test('Roundness round-trips and preserves unknown fields', () {
      final roundness = Roundness.fromJson(<String, Object?>{
        'type': 3,
        'value': 12.5,
        'futureFlag': true,
      });

      expect(roundness.type, 3);
      expect(roundness.roundnessType, RoundnessType.adaptiveRadius);
      expect(roundness.value, 12.5);
      expect(roundness.unknownProperties, <String, Object?>{
        'futureFlag': true,
      });

      final json = roundness.toJson();
      expect(json, <String, Object?>{
        'type': 3,
        'value': 12.5,
        'futureFlag': true,
      });
      expect(Roundness.fromJson(json), roundness);
      expect(Roundness.fromJson(json).hashCode, roundness.hashCode);
    });

    test('BoundElement round-trips and preserves unknown fields', () {
      final bound = BoundElement.fromJson(<String, Object?>{
        'id': 'arrow-1',
        'type': 'arrow',
        'meta': <String, Object?>{'slot': 2},
      });

      expect(bound.id, 'arrow-1');
      expect(bound.type, 'arrow');
      expect(bound.boundType, BoundElementType.arrow);
      expect(bound.toJson(), <String, Object?>{
        'id': 'arrow-1',
        'type': 'arrow',
        'meta': <String, Object?>{'slot': 2},
      });
      expect(BoundElement.fromJson(bound.toJson()), bound);
    });
  });

  group('RawExcalidrawElement', () {
    test('parses defaults when optional fields are omitted', () {
      final element = RawExcalidrawElement.fromJson(<String, Object?>{
        'id': 'el-1',
        'type': 'rectangle',
      });

      expect(element.id, 'el-1');
      expect(element.type, ExcalidrawElementType.rectangle);
      expect(element.rawType, 'rectangle');
      expect(element.x, 0.0);
      expect(element.y, 0.0);
      expect(element.width, 0.0);
      expect(element.height, 0.0);
      expect(element.angle, 0.0);
      expect(element.strokeColor, '#1e1e1e');
      expect(element.backgroundColor, 'transparent');
      expect(element.fillStyle, FillStyle.solid);
      expect(element.strokeWidth, 2.0);
      expect(element.strokeStyle, StrokeStyle.solid);
      expect(element.roughness, 1.0);
      expect(element.opacity, 100);
      expect(element.groupIds, isEmpty);
      expect(element.frameId, isNull);
      expect(element.index, isNull);
      expect(element.roundness, isNull);
      expect(element.seed, 1);
      expect(element.version, 1);
      expect(element.versionNonce, 0);
      expect(element.isDeleted, isFalse);
      expect(element.boundElements, isNull);
      expect(element.updated, 0);
      expect(element.link, isNull);
      expect(element.locked, isFalse);
      expect(element.customData, isNull);
      expect(element.unknownProperties, isEmpty);
    });

    test(
      'round-trips fixture element with customData and unknown properties',
      () {
        final rawFixture = File(
          'test/fixtures/21_links_and_custom_data.excalidraw',
        ).readAsStringSync();
        final doc = jsonDecode(rawFixture) as Map<String, Object?>;
        final elements = doc['elements']! as List<Object?>;
        final firstJson = elements.first! as Map<String, Object?>;

        final element = RawExcalidrawElement.fromJson(firstJson);

        expect(element.id, 'linked-rect');
        expect(element.type, ExcalidrawElementType.rectangle);
        expect(element.link, 'https://excalidraw.com');
        expect(element.customData, <String, Object?>{
          'miDrawTag': 'primary-box',
          'nested': <String, Object?>{'count': 3},
        });
        expect(element.unknownProperties, <String, Object?>{
          'unknownFutureProp': 'preserve-me',
        });

        final serialized = element.toJson();
        expect(serialized, firstJson);
      },
    );

    test('preserves unknown future element type and nested unknown fields', () {
      final input = <String, Object?>{
        'id': 'future-1',
        'type': 'future_widget_v9',
        'x': 10,
        'y': 20,
        'width': 100,
        'height': 50,
        'futureConfig': <String, Object?>{
          'items': <Object?>[1, 'two', true],
        },
      };

      final element = RawExcalidrawElement.fromJson(input);
      expect(element.type, ExcalidrawElementType.unknown);
      expect(element.rawType, 'future_widget_v9');
      expect(element.unknownProperties['futureConfig'], <String, Object?>{
        'items': <Object?>[1, 'two', true],
      });

      final roundTripped = RawExcalidrawElement.fromJson(element.toJson());
      expect(roundTripped, element);
      expect(roundTripped.hashCode, element.hashCode);
    });

    test('enforces immutability on collections and nested maps', () {
      final mutableCustomData = <String, Object?>{
        'nested': <String, Object?>{'count': 1},
      };
      final mutableUnknown = <String, Object?>{
        'tags': <Object?>['a', 'b'],
      };

      final element = RawExcalidrawElement(
        id: 'imm-1',
        rawType: 'rectangle',
        groupIds: <String>['g1'],
        boundElements: <BoundElement>[BoundElement(id: 'arr-1', type: 'arrow')],
        customData: mutableCustomData,
        unknownProperties: mutableUnknown,
      );

      // Mutating caller-owned inputs must not affect the element.
      (mutableCustomData['nested']! as Map<String, Object?>)['count'] = 99;
      (mutableUnknown['tags']! as List<Object?>).add('c');
      expect(
        (element.customData!['nested']! as Map<String, Object?>)['count'],
        1,
      );
      expect(element.unknownProperties['tags'], <Object?>['a', 'b']);

      // Element-exposed collections must throw on mutation.
      expect(() => element.groupIds.add('g2'), throwsUnsupportedError);
      expect(
        () => element.boundElements!.add(BoundElement(id: 'x', type: 'text')),
        throwsUnsupportedError,
      );
      expect(() => element.customData!['extra'] = true, throwsUnsupportedError);
      expect(
        () => element.unknownProperties['extra'] = true,
        throwsUnsupportedError,
      );
    });

    test('copyWith updates fields and supports clearing nullable fields', () {
      final original = RawExcalidrawElement(
        id: 'copy-1',
        rawType: 'rectangle',
        frameId: 'frame-1',
        index: 'a0',
        roundness: Roundness(type: 3),
        boundElements: <BoundElement>[BoundElement(id: 't1', type: 'text')],
        link: 'https://example.com',
        customData: const <String, Object?>{'k': 'v'},
      );

      final cleared = original.copyWith(
        x: 42,
        frameId: null,
        index: null,
        roundness: null,
        boundElements: null,
        link: null,
        customData: null,
      );

      expect(cleared.x, 42.0);
      expect(cleared.frameId, isNull);
      expect(cleared.index, isNull);
      expect(cleared.roundness, isNull);
      expect(cleared.boundElements, isNull);
      expect(cleared.link, isNull);
      expect(cleared.customData, isNull);
      expect(cleared, isNot(original));
    });
  });
}
