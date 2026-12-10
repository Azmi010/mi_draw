import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

ExcalidrawRectangleElement _rect(String id) =>
    ExcalidrawRectangleElement(id: id, x: 40, y: 40, width: 80, height: 60);

void main() {
  group('MiDrawMobileToolbar (T2.28)', () {
    testWidgets('all buttons meet >= 44 dp touch target size (NFR-05)', (
      tester,
    ) async {
      final controller = MiDrawController()
        ..addElement(_rect('r1'), select: true)
        ..addElement(_rect('r2'), select: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MiDrawMobileToolbar(controller: controller),
            ),
          ),
        ),
      );
      await tester.pump();

      final inkWells = find.descendant(
        of: find.byType(MiDrawMobileToolbar),
        matching: find.byType(InkWell),
      );
      expect(inkWells, findsWidgets);

      for (final element in inkWells.evaluate()) {
        final size = element.size!;
        expect(size.width, greaterThanOrEqualTo(44));
        expect(size.height, greaterThanOrEqualTo(44));
      }
    });

    testWidgets('selects tools, toggles tool lock, and triggers undo/redo', (
      tester,
    ) async {
      final controller = MiDrawController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MiDrawMobileToolbar(controller: controller),
            ),
          ),
        ),
      );
      await tester.pump();

      // Switch to rectangle tool.
      await tester.tap(find.byTooltip('Rectangle'));
      await tester.pump();
      expect(controller.activeTool, MiDrawTool.rectangle);

      // Toggle tool lock.
      await tester.tap(find.byTooltip('Lock tool'));
      await tester.pump();
      expect(controller.isToolLocked, isTrue);
      expect(find.byTooltip('Unlock tool'), findsOneWidget);

      // Add an element so undo becomes enabled.
      controller.addElement(_rect('r1'));
      await tester.pump();

      await tester.tap(find.byTooltip('Undo'));
      await tester.pump();
      expect(controller.scene.activeElements, isEmpty);
      expect(controller.canRedo, isTrue);

      await tester.tap(find.byTooltip('Redo'));
      await tester.pump();
      expect(controller.scene.activeElements.length, 1);
    });

    testWidgets('shows contextual duplicate & delete actions when selected', (
      tester,
    ) async {
      final controller = MiDrawController()..addElement(_rect('r1'));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MiDrawMobileToolbar(controller: controller),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byTooltip('Duplicate'), findsNothing);
      expect(find.byTooltip('Delete'), findsNothing);

      controller.selectElement('r1');
      await tester.pump();

      expect(find.byTooltip('Duplicate'), findsOneWidget);
      expect(find.byTooltip('Delete'), findsOneWidget);

      await tester.tap(find.byTooltip('Duplicate'));
      await tester.pump();
      expect(controller.scene.activeElements.length, 2);

      await tester.tap(find.byTooltip('Delete'));
      await tester.pump();
      expect(controller.scene.activeElements.length, 1);
    });

    testWidgets('toggles upward-opening MiDrawStylePanel on style button tap', (
      tester,
    ) async {
      final controller = MiDrawController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 700,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: MiDrawMobileToolbar(controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(MiDrawStylePanel), findsNothing);

      await tester.tap(find.byTooltip('Style properties'));
      await tester.pump();
      expect(find.byType(MiDrawStylePanel), findsOneWidget);

      await tester.tap(find.byTooltip('Style properties'));
      await tester.pump();
      expect(find.byType(MiDrawStylePanel), findsNothing);
    });

    testWidgets('hides editing tools in viewModeEnabled', (tester) async {
      final controller = MiDrawController()..setViewMode(enabled: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MiDrawMobileToolbar(controller: controller),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byTooltip('Hand (Pan)'), findsOneWidget);
      expect(find.byTooltip('Rectangle'), findsNothing);
      expect(find.byTooltip('Undo'), findsNothing);
      expect(find.byTooltip('Style properties'), findsNothing);
    });
  });
}
