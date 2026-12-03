import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('MiDrawController', () {
    test('loads JSON, preserves data on toJson, and notifies listeners', () {
      final controller = MiDrawController();
      addTearDown(controller.dispose);

      var notifications = 0;
      controller.addListener(() => notifications++);

      final raw = jsonEncode(<String, Object?>{
        'type': 'excalidraw',
        'version': 2,
        'source': 'test',
        'elements': <Object?>[
          <String, Object?>{
            'id': 'r1',
            'type': 'rectangle',
            'x': 10,
            'y': 20,
            'width': 100,
            'height': 60,
            'customField': 'kept',
          },
        ],
        'appState': <String, Object?>{
          'scrollX': 25,
          'scrollY': -15,
          'zoom': 1.5,
        },
        'files': <String, Object?>{},
      });

      controller.loadFromJson(raw);
      expect(notifications, 1);
      expect(controller.scene.elements, hasLength(1));
      expect(controller.viewport.scrollX, 25);
      expect(controller.viewport.scrollY, -15);
      expect(controller.viewport.zoom, 1.5);

      final roundTripped =
          jsonDecode(controller.toJson()) as Map<String, Object?>;
      final elements = roundTripped['elements']! as List<Object?>;
      expect((elements.first! as Map<String, Object?>)['customField'], 'kept');
      expect(controller.toJsonMap()['type'], 'excalidraw');
    });

    test('loadFromMap and loadScene respect syncViewport flag', () {
      final controller = MiDrawController(
        initialViewport: const SceneViewport(scrollX: 99, zoom: 2),
      );
      addTearDown(controller.dispose);

      controller.loadFromMap(<String, Object?>{
        'type': 'excalidraw',
        'version': 2,
        'elements': <Object?>[],
        'appState': <String, Object?>{'scrollX': 0, 'zoom': 1},
      }, syncViewport: false);

      expect(controller.viewport.scrollX, 99);
      expect(controller.viewport.zoom, 2);

      controller.loadScene(Scene(appState: AppState(scrollX: 12, zoom: 0.5)));
      expect(controller.viewport.scrollX, 12);
      expect(controller.viewport.zoom, 0.5);
    });

    testWidgets('exports SVG and PNG and controls MiDrawViewer viewport', (
      tester,
    ) async {
      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'box',
              x: 0,
              y: 0,
              width: 800,
              height: 400,
              roughness: 0,
              backgroundColor: '#4dabf7',
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);

      final svg = controller.exportSvg();
      expect(svg, contains('data-id="box"'));

      final png = await tester.runAsync(
        () => controller.exportPng(scale: 1, padding: 10),
      );
      expect(png!.sublist(0, 4), <int>[0x89, 0x50, 0x4E, 0x47]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 300,
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => MiDrawViewer(
                  scene: controller.scene,
                  controller: controller.viewportController,
                  imageCache: controller.imageCache,
                  shapeCache: controller.shapeCache,
                ),
              ),
            ),
          ),
        ),
      );

      controller.fitToContent();
      await tester.pump();
      expect(controller.viewport.zoom, closeTo(352 / 800, 1e-6));

      controller.resetViewport();
      await tester.pump();
      expect(controller.viewport.zoom, 1.0);
      expect(controller.viewport.scrollX, 0.0);
    });
  });
}
