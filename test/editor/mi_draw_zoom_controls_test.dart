import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('MiDrawZoomControls (T2.07)', () {
    testWidgets('zooms in, out, resets to 100%, and fits to content', (
      tester,
    ) async {
      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'r1',
              x: 0,
              y: 0,
              width: 800,
              height: 600,
            ),
          ],
        ),
        initialViewport: const SceneViewport(width: 400, height: 300),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MiDrawZoomControls(controller: controller)),
        ),
      );

      expect(find.text('100%'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();
      expect(find.text('110%'), findsOneWidget);
      expect(controller.viewport.zoom, closeTo(1.1, 1e-6));

      await tester.tap(find.byIcon(Icons.remove));
      await tester.pump();
      expect(find.text('100%'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.remove));
      await tester.pump();
      expect(find.text('90%'), findsOneWidget);

      await tester.tap(find.text('90%'));
      await tester.pump();
      expect(find.text('100%'), findsOneWidget);
      expect(controller.viewport.zoom, 1);

      await tester.tap(find.byIcon(Icons.fit_screen));
      await tester.pump();
      expect(controller.viewport.zoom, lessThan(1));
    });

    testWidgets('disables zoom buttons at minZoom and maxZoom', (tester) async {
      final controller = MiDrawController(
        initialViewport: const SceneViewport(width: 400, height: 300, zoom: 3),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MiDrawZoomControls(
              controller: controller,
              minZoom: 0.5,
              maxZoom: 3,
              showFitToContent: false,
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.fit_screen), findsNothing);
      final addBtn = tester.widget<IconButton>(
        find.ancestor(
          of: find.byIcon(Icons.add),
          matching: find.byType(IconButton),
        ),
      );
      expect(addBtn.onPressed, isNull);

      controller.viewportController.zoomTo(0.5, minZoom: 0.5, maxZoom: 3);
      await tester.pump();

      final removeBtn = tester.widget<IconButton>(
        find.ancestor(
          of: find.byIcon(Icons.remove),
          matching: find.byType(IconButton),
        ),
      );
      expect(removeBtn.onPressed, isNull);
    });
  });
}
