import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

Map<String, Object?> _rectJson({
  String id = 'r1',
  double x = 0,
  double y = 0,
  double width = 100,
  double height = 50,
  bool isDeleted = false,
  String? strokeSharpness,
}) => <String, Object?>{
  'id': id,
  'type': 'rectangle',
  'x': x,
  'y': y,
  'width': width,
  'height': height,
  'angle': 0,
  'strokeColor': '#1e1e1e',
  'backgroundColor': 'transparent',
  'fillStyle': 'solid',
  'strokeWidth': 2,
  'strokeStyle': 'solid',
  'roughness': 1,
  'opacity': 100,
  'groupIds': <String>[],
  'frameId': null,
  'index': 'a0',
  'strokeSharpness': ?strokeSharpness,
  'seed': 42,
  'version': 1,
  'versionNonce': 1,
  'isDeleted': isDeleted,
  'boundElements': null,
  'updated': 1700000000000,
  'link': null,
  'locked': false,
};

void main() {
  group('ExcalidrawLibrary codec (T3.16)', () {
    test('parses and round-trips fixture library_basic.excalidrawlib', () {
      final file = File('test/fixtures/library_basic.excalidrawlib');
      final raw = file.readAsStringSync();

      final lib = ExcalidrawLibrary.fromJsonString(raw);
      expect(lib.type, 'excalidrawlib');
      expect(lib.version, 2);
      expect(lib.source, 'https://excalidraw.com');
      expect(lib.isNotEmpty, isTrue);
      expect(lib.length, 1);

      final item = lib.libraryItems.single;
      expect(item.id, 'lib-item-badge');
      expect(item.status, LibraryItemStatus.published);
      expect(item.created, 1700000000000);
      expect(item.name, 'Badge Icon');
      expect(item.elements.length, 2);
      expect(item.elements[0], isA<ExcalidrawRectangleElement>());
      expect(item.elements[1], isA<ExcalidrawEllipseElement>());

      final serialized = lib.toJsonString(pretty: true);
      final reparsed = ExcalidrawLibrary.fromJsonString(serialized);
      expect(reparsed, lib);
    });

    test('migrates legacy v1 library format to v2', () {
      final v1Json = jsonEncode(<String, Object?>{
        'type': 'excalidrawlib',
        'version': 1,
        'source': 'https://excalidraw.com',
        'library': <Object?>[
          <Object?>[
            _rectJson(id: 'v1-r1', strokeSharpness: 'round'),
            _rectJson(id: 'v1-deleted', isDeleted: true),
          ],
          // Item with only deleted elements should be dropped.
          <Object?>[_rectJson(id: 'only-del', isDeleted: true)],
        ],
      });

      final lib = ExcalidrawLibrary.fromJsonString(
        v1Json,
        defaultStatus: LibraryItemStatus.published,
        nowMs: 1700000001234,
      );

      expect(lib.version, 2);
      expect(lib.libraryItems.length, 1);

      final item = lib.libraryItems.single;
      expect(item.id, isNotEmpty);
      expect(item.status, LibraryItemStatus.published);
      expect(item.created, 1700000001234);
      expect(item.elements.length, 1);
      expect(item.elements.single.id, 'v1-r1');
      // v1 strokeSharpness -> v2 roundness migration ran via SceneRestore.
      expect(item.elements.single.roundness, isNotNull);

      final outJson = lib.toJson();
      expect(outJson['version'], 2);
      expect(outJson.containsKey('library'), isFalse);
      expect(outJson['libraryItems'], isA<List<Object?>>());
    });

    test('preserves unknown properties on library, items, and elements', () {
      final raw = jsonEncode(<String, Object?>{
        'type': 'excalidrawlib',
        'version': 2,
        'source': 'https://example.org',
        'futureHeader': <String, Object?>{'flag': true},
        'libraryItems': <Object?>[
          <String, Object?>{
            'id': 'custom-item',
            'status': 'unpublished',
            'created': 123,
            'error': 'partial warning',
            'customMeta': 'keep-me',
            'elements': <Object?>[
              <String, Object?>{
                'id': 'future-el',
                'type': 'future_widget_v9',
                'x': 10,
                'y': 20,
                'width': 40,
                'height': 40,
                'payload': <String, Object?>{'nested': 7},
              },
            ],
          },
        ],
      });

      final lib = ExcalidrawLibrary.fromJsonString(raw);
      expect(lib.unknownProperties['futureHeader'], <String, Object?>{
        'flag': true,
      });

      final item = lib.libraryItems.single;
      expect(item.error, 'partial warning');
      expect(item.unknownProperties['customMeta'], 'keep-me');
      expect(item.elements.single, isA<ExcalidrawOpaqueElement>());

      final roundTripped = lib.toJson();
      expect(roundTripped['futureHeader'], <String, Object?>{'flag': true});
      final items = roundTripped['libraryItems']! as List<Object?>;
      final itemJson = items.single! as Map<String, Object?>;
      expect(itemJson['customMeta'], 'keep-me');
      expect(itemJson['error'], 'partial warning');
      final elJson =
          (itemJson['elements']! as List<Object?>).single!
              as Map<String, Object?>;
      expect(elJson['type'], 'future_widget_v9');
      expect(elJson['payload'], <String, Object?>{'nested': 7});
    });

    test('tryParse returns null on invalid inputs', () {
      expect(ExcalidrawLibrary.tryParse(null), isNull);
      expect(ExcalidrawLibrary.tryParse(''), isNull);
      expect(ExcalidrawLibrary.tryParse('not json'), isNull);
      expect(ExcalidrawLibrary.tryParse('[]'), isNull);
      expect(
        ExcalidrawLibrary.tryParse('{"type":"excalidraw","elements":[]}'),
        isNull,
      );
      expect(
        ExcalidrawLibrary.tryParse(
          '{"type":"excalidrawlib","version":2,"libraryItems":[]}',
        ),
        isNotNull,
      );
    });

    test('fromJson throws FormatException on invalid payloads', () {
      expect(
        () => ExcalidrawLibrary.fromJson(<String, Object?>{
          'type': 'excalidraw',
          'libraryItems': <Object?>[],
        }),
        throwsFormatException,
      );
      expect(
        () => ExcalidrawLibrary.fromJson(<String, Object?>{
          'type': 'excalidrawlib',
          'version': 2,
        }),
        throwsFormatException,
      );
      expect(
        () => ExcalidrawLibrary.fromJsonString('[1, 2, 3]'),
        throwsFormatException,
      );
    });

    test('LibraryItemStatus.fromWire uses fallback for unknown values', () {
      expect(
        LibraryItemStatus.fromWire('published'),
        LibraryItemStatus.published,
      );
      expect(
        LibraryItemStatus.fromWire('unpublished'),
        LibraryItemStatus.unpublished,
      );
      expect(
        LibraryItemStatus.fromWire(
          'unknown',
          fallback: LibraryItemStatus.published,
        ),
        LibraryItemStatus.published,
      );
    });

    test('supports empty v2 library and copyWith', () {
      final empty = ExcalidrawLibrary();
      expect(empty.isEmpty, isTrue);
      expect(empty.isNotEmpty, isFalse);
      expect(empty.length, 0);

      final item = ExcalidrawLibraryItem(
        id: 'i1',
        created: 100,
        name: 'Box',
        elements: SceneRestore.restoreElements(<Object?>[_rectJson()]),
      );
      final renamed = item.copyWith(clearName: true, error: 'err');
      expect(renamed.name, isNull);
      expect(renamed.error, 'err');
      expect(renamed.copyWith(clearError: true).error, isNull);

      final updated = empty.copyWith(
        source: 'https://custom.local',
        libraryItems: <ExcalidrawLibraryItem>[item],
      );
      expect(updated.source, 'https://custom.local');
      expect(updated.length, 1);
      expect(updated.isNotEmpty, isTrue);
    });
  });
}
