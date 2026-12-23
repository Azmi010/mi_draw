import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

ExcalidrawElement _rect({
  required String id,
  required double x,
  required double y,
  required double width,
  required double height,
  int seed = 11,
}) => SceneRestore.restoreElements(<Object?>[
  <String, Object?>{
    'id': id,
    'type': 'rectangle',
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'seed': seed,
  },
]).single;

void main() {
  group('MiDrawController library API (T3.17)', () {
    test('loads, merges, adds, removes, exports, and clears library items', () {
      final controller = MiDrawController();
      final fixtureRaw = File('test/fixtures/library_basic.excalidrawlib')
          .readAsStringSync();

      final loadedCount = controller.loadLibraryFromJsonString(fixtureRaw);
      expect(loadedCount, 1);
      expect(controller.libraryItems.length, 1);
      expect(controller.libraryItems.single.id, 'lib-item-badge');

      final extraItem = ExcalidrawLibraryItem(
        id: 'custom-box',
        created: 1700000000100,
        name: 'Custom Box',
        elements: SceneRestore.restoreElements(<Object?>[
          <String, Object?>{
            'id': 'cb-1',
            'type': 'rectangle',
            'x': 10,
            'y': 20,
            'width': 80,
            'height': 40,
          },
        ]),
      );
      controller.addLibraryItem(extraItem);
      expect(controller.libraryItems.length, 2);

      // Export & re-import with merge replaces matching IDs without dupes.
      final exported = controller.exportLibraryJson(pretty: true);
      final parsed = ExcalidrawLibrary.fromJsonString(exported);
      expect(parsed.length, 2);
      controller.loadLibrary(parsed, merge: true);
      expect(controller.libraryItems.length, 2);

      expect(controller.removeLibraryItem('custom-box'), isTrue);
      expect(controller.removeLibraryItem('does-not-exist'), isFalse);
      expect(controller.libraryItems.length, 1);

      controller.clearLibrary();
      expect(controller.libraryItems, isEmpty);
    });

    test('addSelectionToLibrary normalizes origin to (0, 0)', () {
      final controller = MiDrawController();
      final rect = controller.addElement(
        _rect(id: 'sel-r1', x: 120, y: 250, width: 60, height: 40),
      );
      controller.selectElement(rect.id);

      final item = controller.addSelectionToLibrary(name: 'Saved Rect');
      expect(item, isNotNull);
      expect(item!.name, 'Saved Rect');
      expect(item.elements.length, 1);
      expect(item.elements.single.x, closeTo(0, 1e-6));
      expect(item.elements.single.y, closeTo(0, 1e-6));
      expect(controller.libraryItems.length, 1);
    });

    test(
      'insertLibraryItem remaps IDs, centers elements, and supports undo',
      () {
        final controller = MiDrawController();
        final fixtureRaw = File('test/fixtures/library_basic.excalidrawlib')
            .readAsStringSync();
        controller.loadLibraryFromJsonString(fixtureRaw);

        final item = controller.libraryItems.single;
        final inserted = controller.insertLibraryItem(
          item,
          centerAt: const Point2D(200, 150),
        );
        expect(inserted.length, 2);
        expect(controller.scene.activeElements.length, 2);
        // IDs must be freshly generated (not colliding with library template IDs).
        expect(inserted.map((e) => e.id), isNot(contains('li-rect')));
        expect(inserted.map((e) => e.id), isNot(contains('li-dot')));
        // Common bounds centered around (200, 150).
        final bounds = getCommonBounds(inserted);
        expect(bounds.center.x, closeTo(200, 1e-3));
        expect(bounds.center.y, closeTo(150, 1e-3));
        // Inserted elements are selected.
        expect(
          controller.selectedElementIds,
          equals(<String>{for (final e in inserted) e.id}),
        );
        // Group IDs remapped consistently.
        final groupA = inserted[0].groupIds;
        final groupB = inserted[1].groupIds;
        expect(groupA, isNotEmpty);
        expect(groupA, equals(groupB));
        expect(groupA, isNot(contains('li-g1')));

        // Undo removes the inserted item cleanly.
        controller.undo();
        expect(controller.scene.activeElements, isEmpty);
      },
    );
  });

  group('MiDrawLibraryPanel widget (T3.17)', () {
    testWidgets('shows empty state when no library items are loaded', (
      tester,
    ) async {
      final controller = MiDrawController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MiDrawLibraryPanel(controller: controller)),
        ),
      );

      expect(find.text('Library (0)'), findsOneWidget);
      expect(find.textContaining('No library items yet.'), findsOneWidget);
    });

    testWidgets('renders thumbnails, inserts on tap, and removes item', (
      tester,
    ) async {
      final controller = MiDrawController();
      final fixtureRaw = File('test/fixtures/library_basic.excalidrawlib')
          .readAsStringSync();
      controller.loadLibraryFromJsonString(fixtureRaw);

      ExcalidrawLibraryItem? callbackItem;
      List<ExcalidrawElement>? callbackElements;
      var importTapped = false;
      var exportTapped = false;
      var closeTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: MiDrawLibraryPanel(
                controller: controller,
                onItemInserted: (item, inserted) {
                  callbackItem = item;
                  callbackElements = inserted;
                },
                onImportPressed: () => importTapped = true,
                onExportPressed: () => exportTapped = true,
                onClose: () => closeTapped = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Library (1)'), findsOneWidget);
      expect(find.text('Badge Icon'), findsOneWidget);
      expect(
        find.byKey(const Key('mi_draw_library_item_lib-item-badge')),
        findsOneWidget,
      );

      // Header callbacks fire.
      await tester.tap(find.byKey(const Key('mi_draw_library_import')));
      await tester.tap(find.byKey(const Key('mi_draw_library_export')));
      await tester.tap(find.byKey(const Key('mi_draw_library_close')));
      expect(importTapped, isTrue);
      expect(exportTapped, isTrue);
      expect(closeTapped, isTrue);

      // Tap tile inserts item into scene.
      await tester.tap(
        find.byKey(const Key('mi_draw_library_item_lib-item-badge')),
      );
      await tester.pump();
      expect(controller.scene.activeElements.length, 2);
      expect(callbackItem?.id, 'lib-item-badge');
      expect(callbackElements?.length, 2);

      // Remove button deletes the item from the library panel.
      await tester.tap(
        find.byKey(const Key('mi_draw_library_remove_lib-item-badge')),
      );
      await tester.pump();
      expect(controller.libraryItems, isEmpty);
      expect(find.text('Library (0)'), findsOneWidget);
    });

    testWidgets('saves current selection into library from panel button', (
      tester,
    ) async {
      final controller = MiDrawController();
      final rect = controller.addElement(
        _rect(id: 'r1', x: 20, y: 30, width: 90, height: 50, seed: 7),
      );
      controller.selectElement(rect.id);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MiDrawLibraryPanel(controller: controller)),
        ),
      );

      await tester.tap(find.byKey(const Key('mi_draw_library_add_selection')));
      await tester.pump();
      expect(controller.libraryItems.length, 1);
      expect(find.text('Library (1)'), findsOneWidget);
    });

    testWidgets('disables insertion and hides mutation controls in view mode', (
      tester,
    ) async {
      final controller = MiDrawController()..setViewMode(enabled: true);
      final fixtureRaw = File('test/fixtures/library_basic.excalidrawlib')
          .readAsStringSync();
      controller.loadLibraryFromJsonString(fixtureRaw);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MiDrawLibraryPanel(controller: controller)),
        ),
      );

      expect(
        find.byKey(const Key('mi_draw_library_add_selection')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('mi_draw_library_remove_lib-item-badge')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const Key('mi_draw_library_item_lib-item-badge')),
      );
      await tester.pump();
      expect(controller.scene.activeElements, isEmpty);
    });
  });
}
