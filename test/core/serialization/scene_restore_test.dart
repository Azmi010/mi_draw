import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('SceneRestore legacy migrations and repairs', () {
    test('normalizes legacy v1 fixture 24_legacy_v1_stroke_sharpness', () {
      final raw = File('test/fixtures/24_legacy_v1_stroke_sharpness.excalidraw')
          .readAsStringSync();
      final scene = SceneRestore.restoreSceneFromJsonString(raw);

      expect(scene.elements, isNotEmpty);

      // Legacy "draw" migrated to "line"
      expect(scene.elements.any((e) => e.rawType == 'draw'), isFalse);

      // Legacy strokeSharpness -> roundness
      final rects = scene.elements.whereType<ExcalidrawRectangleElement>();
      expect(
        rects.any((r) => r.roundness?.type == RoundnessType.legacy.jsonValue),
        isTrue,
      );

      // Legacy "font": "20px Virgil" -> fontSize 20, fontFamily 1, valid lineHeight
      final texts = scene.elements.whereType<ExcalidrawTextElement>();
      for (final t in texts) {
        expect(t.lineHeight.isFinite, isTrue);
        expect(t.lineHeight, greaterThan(0));
      }
    });

    test(
      'normalizes non-zero linear origin in 25_legacy_non_zero_linear_origin',
      () {
        final raw = File(
          'test/fixtures/25_legacy_non_zero_linear_origin.excalidraw',
        ).readAsStringSync();
        final scene = SceneRestore.restoreSceneFromJsonString(raw);

        // Single-point invisible arrow should be filtered out, remaining linear
        // elements must start at (0, 0).
        for (final linear
            in scene.elements.whereType<ExcalidrawLinearElement>()) {
          expect(linear.points.length, greaterThanOrEqualTo(2));
          expect(linear.points.first, const Point2D(0, 0));
        }
      },
    );

    test(
      'filters selection, duplicates IDs, normalizes negative dims & links',
      () {
        final elements = SceneRestore.restoreElements(<Object?>[
          <String, Object?>{'id': 'sel', 'type': 'selection'},
          <String, Object?>{
            'id': 'zero',
            'type': 'rectangle',
            'width': 0,
            'height': 0,
          },
          <String, Object?>{
            'id': 'neg',
            'type': 'rectangle',
            'x': 100,
            'y': 100,
            'width': -40,
            'height': -20,
            'boundElementIds': <Object?>['arr-1'],
            'link': '  javascript:alert(1)  ',
          },
          <String, Object?>{
            'id': 'neg',
            'type': 'ellipse',
            'width': 50,
            'height': 50,
          },
          <String, Object?>{
            'id': 'arr-1',
            'type': 'arrow',
            'points': null,
            'width': 30,
            'height': 10,
            'startBinding': <String, Object?>{'elementId': 'missing'},
          },
          <String, Object?>{
            'id': 'future-1',
            'type': 'future_widget_v9',
            'customPayload': true,
          },
        ]);

        // 'sel' and 'zero' dropped; 4 elements remain.
        expect(elements, hasLength(4));

        final rect = elements[0] as ExcalidrawRectangleElement;
        expect(rect.x, 60);
        expect(rect.y, 80);
        expect(rect.width, 40);
        expect(rect.height, 20);
        expect(rect.link, 'about:blank');

        // Duplicate ID reassigned.
        expect(elements[1].id, isNot('neg'));

        // Missing points synthesized without crash, dangling binding cleared.
        final arrow = elements[2] as ExcalidrawArrowElement;
        expect(arrow.points, const <Point2D>[Point2D(0, 0), Point2D(30, 10)]);
        expect(arrow.startBinding, isNull);

        // Unknown future element preserved opaquely.
        expect(elements[3], isA<ExcalidrawOpaqueElement>());
        expect(elements[3].toJson()['customPayload'], isTrue);
      },
    );

    test(
      'repairs dangling frameId, containerId, and extreme self-bound elbow',
      () {
        final elements = SceneRestore.restoreElements(<Object?>[
          <String, Object?>{
            'id': 'box-1',
            'type': 'rectangle',
            'width': 100,
            'height': 60,
            'frameId': 'missing-frame',
            'boundElements': <Object?>[
              <String, Object?>{'id': 'txt-1', 'type': 'text'},
              <String, Object?>{'id': 'txt-1', 'type': 'text'},
              <String, Object?>{'id': 'missing-target', 'type': 'arrow'},
            ],
          },
          <String, Object?>{
            'id': 'txt-1',
            'type': 'text',
            'text': 'Label',
            'width': 50,
            'height': 20,
          },
          <String, Object?>{
            'id': 'txt-orphan',
            'type': 'text',
            'text': 'Orphan',
            'width': 50,
            'height': 20,
            'containerId': 'missing-box',
          },
          <String, Object?>{
            'id': 'eb-self',
            'type': 'arrow',
            'elbowed': true,
            'points': <Object?>[
              <Object?>[0, 0],
              <Object?>[2000000, 0],
            ],
            'startBinding': <String, Object?>{
              'elementId': 'box-1',
              'fixedPoint': <Object?>[0.5, 0],
            },
            'endBinding': <String, Object?>{
              'elementId': 'box-1',
              'fixedPoint': <Object?>[1, 0.5],
            },
          },
        ]);

        final box = elements[0] as ExcalidrawRectangleElement;
        expect(box.frameId, isNull);
        expect(box.boundElements, hasLength(1));
        expect(box.boundElements!.first.id, 'txt-1');

        final boundText = elements[1] as ExcalidrawTextElement;
        expect(boundText.containerId, 'box-1');

        final orphanText = elements[2] as ExcalidrawTextElement;
        expect(orphanText.containerId, isNull);

        final elbow = elements[3] as ExcalidrawArrowElement;
        expect(elbow.points, hasLength(4));
        expect(
          elbow.points.every((p) => p.x.abs() < 1e6 && p.y.abs() < 1e6),
          isTrue,
        );
      },
    );

    test('normalizes appState legacy fields and clamps zoom/grid', () {
      final appState = SceneRestore.restoreAppState(<String, Object?>{
        'zoom': 99.0,
        'gridSize': 0,
        'gridStep': 500,
        'openSidebar': 'library',
        'isSidebarDocked': true,
        'activeTool': <String, Object?>{'type': 'eraser', 'locked': true},
      });

      expect(appState.zoom, 30.0);
      expect(appState.gridSize, 1);
      expect(appState.gridStep, 100);
      expect(appState.unknownProperties['openSidebar'], <String, Object?>{
        'name': 'default',
      });
      expect(
        appState.unknownProperties['defaultSidebarDockedPreference'],
        isTrue,
      );
      expect(
        (appState.unknownProperties['activeTool']!
            as Map<String, Object?>)['type'],
        'selection',
      );
    });
  });
}
