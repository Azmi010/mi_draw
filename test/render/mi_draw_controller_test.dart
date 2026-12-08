import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

class _SteppedRandom implements math.Random {
  var _next = 100;

  @override
  int nextInt(int max) => (_next++) % max;

  @override
  double nextDouble() => 0;

  @override
  bool nextBool() => false;
}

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

    test('manages active tool, tool lock, and viewMode restrictions', () {
      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(id: 'r1', width: 50, height: 50),
          ],
        ),
      );
      addTearDown(controller.dispose);

      var notifications = 0;
      controller.addListener(() => notifications++);

      expect(controller.activeTool, MiDrawTool.selection);
      expect(controller.isToolLocked, isFalse);
      expect(controller.viewModeEnabled, isFalse);

      controller.setTool(MiDrawTool.rectangle, locked: true);
      expect(controller.activeTool, MiDrawTool.rectangle);
      expect(controller.isToolLocked, isTrue);
      expect(notifications, 1);

      // No notification when state is unchanged.
      controller.setTool(MiDrawTool.rectangle, locked: true);
      expect(notifications, 1);

      controller.setToolLocked(locked: false);
      expect(controller.isToolLocked, isFalse);
      expect(notifications, 2);

      controller.selectElement('r1');
      expect(controller.selectedElementIds, <String>{'r1'});
      expect(notifications, 3);

      // Entering view mode clears selection and switches drawing tools to hand.
      controller.setViewMode(enabled: true);
      expect(controller.viewModeEnabled, isTrue);
      expect(controller.activeTool, MiDrawTool.hand);
      expect(controller.selectedElementIds, isEmpty);
      expect(notifications, 4);

      // Drawing tools and editing are ignored in view mode.
      controller.setTool(MiDrawTool.ellipse);
      expect(controller.activeTool, MiDrawTool.hand);
      controller.setEditingElement('r1');
      expect(controller.editingElementId, isNull);
      expect(notifications, 4);

      // Selection tool is still allowed in view mode.
      controller.setTool(MiDrawTool.selection);
      expect(controller.activeTool, MiDrawTool.selection);
      expect(notifications, 5);

      controller.setViewMode(enabled: false);
      expect(controller.viewModeEnabled, isFalse);
      expect(notifications, 6);
    });

    test('manages element selection and ignores deleted/missing elements', () {
      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(id: 'r1', width: 40, height: 40),
            ExcalidrawEllipseElement(id: 'e1', width: 40, height: 40),
            ExcalidrawDiamondElement(
              id: 'd1',
              width: 40,
              height: 40,
              isDeleted: true,
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);

      controller.selectElement('r1');
      expect(controller.selectedElementIds, <String>{'r1'});
      expect(controller.hasSelection, isTrue);
      expect(controller.isSelected('r1'), isTrue);
      expect(controller.selectedElements.map((e) => e.id), <String>['r1']);

      controller.selectElement('e1', addToSelection: true);
      expect(controller.selectedElementIds, <String>{'r1', 'e1'});

      // Soft-deleted and unknown IDs are ignored.
      controller
        ..selectElement('d1', addToSelection: true)
        ..selectElement('missing', addToSelection: true);
      expect(controller.selectedElementIds, <String>{'r1', 'e1'});

      controller.toggleElementSelection('r1');
      expect(controller.selectedElementIds, <String>{'e1'});

      controller.toggleElementSelection('r1');
      expect(controller.selectedElementIds, <String>{'e1', 'r1'});

      controller.deselectElement('e1');
      expect(controller.selectedElementIds, <String>{'r1'});

      controller.selectAll();
      expect(controller.selectedElementIds, <String>{'r1', 'e1'});

      controller.clearSelection();
      expect(controller.selectedElementIds, isEmpty);
      expect(controller.hasSelection, isFalse);

      // Single select of unknown ID clears current selection.
      controller
        ..selectElement('r1')
        ..selectElement('missing');
      expect(controller.selectedElementIds, isEmpty);
    });

    test(
      'manages editingElementId and clears selection/editing on loadScene',
      () {
        final controller = MiDrawController(
          initialScene: Scene(
            elements: <ExcalidrawElement>[
              ExcalidrawTextElement(id: 't1', text: 'Hello'),
            ],
          ),
        );
        addTearDown(controller.dispose);

        controller
          ..selectElement('t1')
          ..setEditingElement('t1');
        expect(controller.editingElementId, 't1');

        // Setting tool clears editingElementId.
        controller.setTool(MiDrawTool.rectangle);
        expect(controller.editingElementId, isNull);

        controller.setEditingElement('t1');
        expect(controller.editingElementId, 't1');

        // Loading a new scene clears selection and editingElementId.
        controller.loadScene(Scene());
        expect(controller.selectedElementIds, isEmpty);
        expect(controller.editingElementId, isNull);
      },
    );

    test('updates currentStyle and appState', () {
      final controller = MiDrawController();
      addTearDown(controller.dispose);

      var notifications = 0;
      controller
        ..addListener(() => notifications++)
        ..updateCurrentStyle(
          (style) => style.copyWith(
            strokeColor: '#e03131',
            strokeWidth: 4,
            roughness: 0,
          ),
        );
      expect(controller.currentStyle.strokeColor, '#e03131');
      expect(controller.currentStyle.strokeWidth, 4);
      expect(controller.currentStyle.roughness, 0);
      expect(notifications, 1);

      controller
        ..setTheme(ExcalidrawTheme.dark)
        ..setViewBackgroundColor('#121212')
        ..setGridModeEnabled(enabled: true)
        ..setGridSize(25);

      expect(controller.appState.theme, ExcalidrawTheme.dark);
      expect(controller.appState.viewBackgroundColor, '#121212');
      expect(controller.appState.gridModeEnabled, isTrue);
      expect(controller.appState.gridSize, 25);
      expect(notifications, 5);

      expect(() => controller.setGridSize(0), throwsArgumentError);

      controller.updateAppState(
        (app) => app.copyWith(scrollX: 42, scrollY: -18, zoom: 1.5),
        syncViewport: true,
      );
      expect(controller.viewport.scrollX, 42);
      expect(controller.viewport.scrollY, -18);
      expect(controller.viewport.zoom, 1.5);
    });

    test(
      'adds, updates, and soft-deletes elements with version metadata bumps',
      () {
        var now = 1000;
        final controller = MiDrawController(
          random: _SteppedRandom(),
          clock: () => now += 50,
        );
        addTearDown(controller.dispose);

        var notifications = 0;
        controller.addListener(() => notifications++);

        final r1 = ExcalidrawRectangleElement(
          id: 'r1',
          x: 10,
          y: 20,
          width: 100,
          height: 50,
        );
        final t1 = ExcalidrawTextElement(id: 't1', text: 'Label');

        final added = controller.addElements(<ExcalidrawElement>[
          r1,
          t1,
        ], select: true);
        expect(added, hasLength(2));
        expect(controller.scene.elements, hasLength(2));
        expect(controller.selectedElementIds, <String>{'r1', 't1'});
        expect(notifications, 1);

        // Update single element bumps version, versionNonce, and updated.
        final updatedRect = controller.updateElement(
          'r1',
          (current) => (current as ExcalidrawRectangleElement).copyWith(x: 40),
        );
        expect(updatedRect, isNotNull);
        expect(updatedRect!.x, 40);
        expect(updatedRect.version, 2);
        expect(updatedRect.versionNonce, 100);
        expect(updatedRect.updated, 1050);
        expect(notifications, 2);

        // No-op update does not bump version or notify listeners.
        final unchanged = controller.updateElement(
          'r1',
          (current) => (current as ExcalidrawRectangleElement).copyWith(x: 40),
        );
        expect(unchanged!.version, 2);
        expect(notifications, 2);

        // Unknown element returns null without notifying.
        expect(
          controller.updateElement('missing', (current) => current),
          isNull,
        );
        expect(notifications, 2);

        // Batch update notifies once and bumps all changed elements.
        final batchUpdated = controller.updateElements(<String>[
          'r1',
          't1',
        ], (current) => current.copyWithVersion(isDeleted: false));
        expect(batchUpdated, hasLength(2));
        expect(notifications, 2); // No fields changed.

        final batchMoved = controller.updateElements(
          <String>['r1', 't1'],
          (current) => switch (current) {
            ExcalidrawRectangleElement rect => rect.copyWith(y: 80),
            ExcalidrawTextElement text => text.copyWith(y: 90),
            _ => current,
          },
        );
        expect(batchMoved.map((e) => e.version), <int>[3, 2]);
        expect(batchMoved.map((e) => e.versionNonce), <int>[101, 102]);
        expect(batchMoved.map((e) => e.updated), <int>[1100, 1150]);
        expect(notifications, 3);

        // Soft-delete clears selection and editingElementId and bumps version.
        controller.setEditingElement('t1');
        expect(notifications, 4);

        final deleted = controller.deleteElements(<String>['t1']);
        expect(deleted, hasLength(1));
        expect(deleted.first.isDeleted, isTrue);
        expect(deleted.first.version, 3);
        expect(deleted.first.versionNonce, 103);
        expect(deleted.first.updated, 1200);
        expect(controller.getElementById('t1'), isNull);
        expect(
          controller.getElementById('t1', includeDeleted: true)?.isDeleted,
          isTrue,
        );
        expect(controller.selectedElementIds, <String>{'r1'});
        expect(controller.editingElementId, isNull);
        expect(notifications, 5);
      },
    );

    test('zoomIn, zoomOut, and resetZoom clamp and update viewport', () {
      final controller = MiDrawController(
        initialViewport: const SceneViewport(width: 400, height: 300),
      );
      addTearDown(controller.dispose);

      expect(controller.viewport.zoom, 1);

      controller.zoomIn();
      expect(controller.viewport.zoom, closeTo(1.1, 1e-6));

      controller.zoomOut(step: 0.3);
      expect(controller.viewport.zoom, closeTo(0.8, 1e-6));

      controller.resetZoom();
      expect(controller.viewport.zoom, 1);

      controller.zoomOut(step: 2, minZoom: 0.25);
      expect(controller.viewport.zoom, 0.25);

      controller.zoomIn(step: 10, maxZoom: 3);
      expect(controller.viewport.zoom, 3);
    });

    test('moveSelectedElements translates unlocked active elements', () {
      var now = 2000;
      final controller = MiDrawController(
        random: _SteppedRandom(),
        clock: () => now += 10,
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'r1',
              x: 10,
              y: 20,
              width: 50,
              height: 40,
            ),
            ExcalidrawEllipseElement(
              id: 'e1',
              x: 100,
              y: 120,
              width: 60,
              height: 60,
            ),
            ExcalidrawRectangleElement(
              id: 'locked',
              x: 200,
              y: 200,
              width: 40,
              height: 40,
              locked: true,
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);

      controller.selectElements(const <String>['r1', 'e1', 'locked']);
      final moved = controller.moveSelectedElements(dx: 25, dy: -10);
      expect(moved, hasLength(3));

      expect(controller.getElementById('r1')!.x, 35);
      expect(controller.getElementById('r1')!.y, 10);
      expect(controller.getElementById('r1')!.version, 2);

      expect(controller.getElementById('e1')!.x, 125);
      expect(controller.getElementById('e1')!.y, 110);
      expect(controller.getElementById('e1')!.version, 2);

      expect(controller.getElementById('locked')!.x, 200);
      expect(controller.getElementById('locked')!.y, 200);
      expect(controller.getElementById('locked')!.version, 1);

      controller.bumpElementsVersion(const <String>['r1']);
      expect(controller.getElementById('r1')!.version, 3);
    });

    test(
      'resizeSelectedElements resizes unlocked shapes and bumps version',
      () {
        final controller = MiDrawController(
          initialScene: Scene(
            elements: <ExcalidrawElement>[
              ExcalidrawRectangleElement(
                id: 'r1',
                x: 20,
                y: 30,
                width: 100,
                height: 50,
              ),
            ],
          ),
        );
        addTearDown(controller.dispose);

        controller.selectElement('r1');
        final resized = controller.resizeSelectedElements(
          handle: TransformHandleType.se,
          startPointer: const Point2D(120, 80),
          currentPointer: const Point2D(160, 90),
          keepAspectRatio: true,
        );
        expect(resized, hasLength(1));
        final r1 = controller.getElementById('r1')!;
        expect(r1.width, closeTo(140, 1e-6));
        expect(r1.height, closeTo(70, 1e-6));
        expect(r1.version, 2);
      },
    );

    test(
      'resizeSelectedElements resizes unlocked shapes and bumps version',
      () {
        final controller = MiDrawController(
          initialScene: Scene(
            elements: <ExcalidrawElement>[
              ExcalidrawRectangleElement(
                id: 'r1',
                x: 20,
                y: 30,
                width: 100,
                height: 50,
              ),
            ],
          ),
        );
        addTearDown(controller.dispose);

        controller.selectElement('r1');
        final resized = controller.resizeSelectedElements(
          handle: TransformHandleType.se,
          startPointer: const Point2D(120, 80),
          currentPointer: const Point2D(160, 90),
          keepAspectRatio: true,
        );
        expect(resized, hasLength(1));
        final r1 = controller.getElementById('r1')!;
        expect(r1.width, closeTo(140, 1e-6));
        expect(r1.height, closeTo(70, 1e-6));
        expect(r1.version, 2);
      },
    );

    test(
      'rotateSelectedElements rotates unlocked elements and bumps version',
      () {
        final controller = MiDrawController(
          initialScene: Scene(
            elements: <ExcalidrawElement>[
              ExcalidrawRectangleElement(
                id: 'r1',
                x: 100,
                y: 100,
                width: 100,
                height: 60,
              ),
            ],
          ),
        );
        addTearDown(controller.dispose);

        controller.selectElement('r1');
        final rotated = controller.rotateSelectedElements(
          startPointer: const Point2D(150, 74),
          currentPointer: const Point2D(206, 130),
          snapAngle: true,
        );
        expect(rotated, hasLength(1));
        final r1 = controller.getElementById('r1')!;
        expect(r1.angle, closeTo(math.pi / 2, 1e-6));
        expect(r1.version, 2);
      },
    );

    test(
      'rotateSelectedElements rotates unlocked elements and bumps version',
      () {
        final controller = MiDrawController(
          initialScene: Scene(
            elements: <ExcalidrawElement>[
              ExcalidrawRectangleElement(
                id: 'r1',
                x: 100,
                y: 100,
                width: 100,
                height: 60,
              ),
            ],
          ),
        );
        addTearDown(controller.dispose);

        controller.selectElement('r1');
        final rotated = controller.rotateSelectedElements(
          startPointer: const Point2D(150, 74),
          currentPointer: const Point2D(206, 130),
          snapAngle: true,
        );
        expect(rotated, hasLength(1));
        final r1 = controller.getElementById('r1')!;
        expect(r1.angle, closeTo(math.pi / 2, 1e-6));
        expect(r1.version, 2);
      },
    );
  });
}
