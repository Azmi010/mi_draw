import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('MiDrawConfig & MiDrawTheme (T2.30)', () {
    test('defaults, copyWith, and value equality', () {
      const config = MiDrawConfig();
      expect(config.viewMode, isFalse);
      expect(config.showToolbar, isTrue);
      expect(config.showZoomControls, isFalse);
      expect(config.showMenu, isFalse);
      expect(config.theme, MiDrawTheme.light);

      final updated = config.copyWith(
        viewMode: true,
        showToolbar: false,
        showZoomControls: true,
        showMenu: true,
        theme: MiDrawTheme.dark,
      );
      expect(updated.viewMode, isTrue);
      expect(updated.showToolbar, isFalse);
      expect(updated.showZoomControls, isTrue);
      expect(updated.showMenu, isTrue);
      expect(updated.theme, MiDrawTheme.dark);
      expect(updated == config, isFalse);
      expect(updated, updated.copyWith());
      expect(updated.hashCode, updated.copyWith().hashCode);
    });

    test('MiDrawTheme resolves ExcalidrawTheme and Brightness', () {
      expect(
        MiDrawTheme.light.resolveExcalidrawTheme(Brightness.dark),
        ExcalidrawTheme.light,
      );
      expect(
        MiDrawTheme.dark.resolveExcalidrawTheme(Brightness.light),
        ExcalidrawTheme.dark,
      );
      expect(
        MiDrawTheme.system.resolveExcalidrawTheme(Brightness.dark),
        ExcalidrawTheme.dark,
      );
      expect(
        MiDrawTheme.system.resolveExcalidrawTheme(Brightness.light),
        ExcalidrawTheme.light,
      );
      expect(
        MiDrawTheme.dark.resolveBrightness(Brightness.light),
        Brightness.dark,
      );
    });

    testWidgets('shows and hides toolbar and zoom controls via MiDrawConfig', (
      tester,
    ) async {
      final controller = MiDrawController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MiDrawCanvas(
              controller: controller,
              config: const MiDrawConfig(showZoomControls: true),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(MiDrawMobileToolbar), findsOneWidget);
      expect(find.byType(MiDrawZoomControls), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MiDrawCanvas(
              controller: controller,
              config: const MiDrawConfig(showToolbar: false),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(MiDrawMobileToolbar), findsNothing);
      expect(find.byType(MiDrawZoomControls), findsNothing);
    });

    testWidgets(
      'syncs viewMode and applies dark theme to canvas and overlays',
      (tester) async {
        final controller = MiDrawController();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MiDrawCanvas(
                controller: controller,
                config: const MiDrawConfig(
                  viewMode: true,
                  theme: MiDrawTheme.dark,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(controller.viewModeEnabled, isTrue);

        final toolbarContext = tester.element(find.byType(MiDrawMobileToolbar));
        expect(Theme.of(toolbarContext).brightness, Brightness.dark);

        final customPaints = tester.widgetList<CustomPaint>(
          find.descendant(
            of: find.byType(MiDrawCanvas),
            matching: find.byType(CustomPaint),
          ),
        );
        final scenePainter = customPaints
            .map((w) => w.painter)
            .whereType<ScenePainter>()
            .single;
        expect(scenePainter.scene.appState.theme, ExcalidrawTheme.dark);
      },
    );
  });
}
