import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

Widget _wrap(Widget child, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1971C2),
          brightness: brightness,
        ),
      ),
      home: Scaffold(body: Center(child: child)),
    );

void _expectMinSize(WidgetTester tester, Finder finder, double minDp) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(minDp));
  expect(size.height, greaterThanOrEqualTo(minDp));
}

void main() {
  group('Accessibility & semantics audit (T5.03 / NFR-05)', () {
    testWidgets(
      'MiDrawMobileToolbar buttons meet 44dp and expose clean semantics',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final controller = MiDrawController(
            initialScene: Scene(
              elements: <ExcalidrawElement>[
                ExcalidrawRectangleElement(
                  id: 'r1',
                  x: 10,
                  y: 10,
                  width: 80,
                  height: 60,
                ),
              ],
            ),
          )..selectElements(const <String>['r1']);
          addTearDown(controller.dispose);

          await tester.pumpWidget(
            _wrap(
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: MiDrawMobileToolbar(controller: controller),
              ),
            ),
          );

          for (final label in const <String>[
            'Undo',
            'Redo',
            'Rectangle',
            'Hand (Pan)',
            'Lock tool',
            'Style properties',
            'Duplicate selected',
            'Delete selected',
          ]) {
            final finder = find.bySemanticsLabel(label);
            expect(finder, findsOneWidget, reason: 'Missing semantics: $label');
            _expectMinSize(tester, finder, 44);
          }

          final rectNode = tester.getSemantics(
            find.bySemanticsLabel('Rectangle'),
          );
          expect(rectNode.label, 'Rectangle');
          expect(rectNode.flagsCollection.isButton, isTrue);

          final redoNode = tester.getSemantics(find.bySemanticsLabel('Redo'));
          expect(controller.canRedo, isFalse);
          expect(redoNode.flagsCollection.isEnabled, ui.Tristate.isFalse);
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'MiDrawZoomControls meets 44dp targets and reports enabled state',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final controller = MiDrawController();
          addTearDown(controller.dispose);

          await tester.pumpWidget(
            _wrap(MiDrawZoomControls(controller: controller)),
          );

          for (final label in const <String>[
            'Zoom out',
            'Reset zoom (100%)',
            'Zoom in',
            'Fit to content',
          ]) {
            final finder = find.bySemanticsLabel(label);
            expect(finder, findsOneWidget, reason: 'Missing semantics: $label');
            _expectMinSize(tester, finder, 44);
          }

          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'MiDrawColorPanel swatches, segments, and hex field expose labels',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final controller = MiDrawController();
          addTearDown(controller.dispose);

          await tester.pumpWidget(
            _wrap(
              SingleChildScrollView(
                child: MiDrawColorPanel(controller: controller),
              ),
            ),
          );

          final strokeSwatch = find.bySemanticsLabel('Stroke color #1e1e1e');
          expect(strokeSwatch, findsOneWidget);
          _expectMinSize(tester, strokeSwatch, 44);

          final bgSwatch = find.bySemanticsLabel(
            'Background color transparent',
          );
          expect(bgSwatch, findsOneWidget);
          _expectMinSize(tester, bgSwatch, 44);

          expect(find.bySemanticsLabel('Stroke hex'), findsOneWidget);
          expect(find.bySemanticsLabel('Background hex'), findsOneWidget);
          expect(
            find.bySemanticsLabel(RegExp('Stroke hex color')),
            findsOneWidget,
          );

          final applyBtn = find.byTooltip('Apply hex color');
          _expectMinSize(tester, applyBtn, 44);
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'MiDrawStylePanel and MiDrawTextPanel meet 44dp and semantics',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final controller = MiDrawController();
          addTearDown(controller.dispose);

          await tester.pumpWidget(
            _wrap(
              SingleChildScrollView(
                child: MiDrawStylePanel(controller: controller, showText: true),
              ),
            ),
          );

          for (final label in const <String>[
            'Fill hachure',
            'Stroke width bold',
            'Stroke style solid',
            'Roughness artist',
            'Edges round',
            'Font Nunito',
            'Font size M',
            'Text align left',
          ]) {
            final finder = find.bySemanticsLabel(label);
            expect(finder, findsOneWidget, reason: 'Missing semantics: $label');
            _expectMinSize(tester, finder, 44);
          }

          expect(
            find.byWidgetPredicate(
              (w) =>
                  w is Semantics &&
                  w.properties.slider == true &&
                  w.properties.label == 'Opacity',
            ),
            findsOneWidget,
          );
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'MiDrawLibraryPanel header buttons are 44dp and tile actions are split',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final controller = MiDrawController()
            ..addLibraryItem(
              ExcalidrawLibraryItem(
                id: 'item-1',
                created: 1700000000000,
                name: 'Card',
                elements: <ExcalidrawElement>[
                  ExcalidrawRectangleElement(
                    id: 'lr1',
                    x: 0,
                    y: 0,
                    width: 60,
                    height: 40,
                  ),
                ],
              ),
            );
          addTearDown(controller.dispose);

          await tester.pumpWidget(
            _wrap(
              MiDrawLibraryPanel(
                controller: controller,
                onImportPressed: () {},
                onExportPressed: () {},
                onClose: () {},
              ),
            ),
          );

          for (final key in const <String>[
            'mi_draw_library_import',
            'mi_draw_library_export',
            'mi_draw_library_close',
          ]) {
            _expectMinSize(tester, find.byKey(Key(key)), 44);
          }

          expect(find.bySemanticsLabel('Insert Card'), findsOneWidget);
          expect(find.bySemanticsLabel('Remove Card'), findsOneWidget);
          _expectMinSize(
            tester,
            find.byKey(const Key('mi_draw_library_remove_item-1')),
            32,
          );
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets('MiDrawTextOverlay exposes text field semantics', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        final textEl = ExcalidrawTextElement(
          id: 't1',
          x: 20,
          y: 20,
          width: 120,
          height: 30,
          text: 'Hello',
        );
        final controller = MiDrawController(
          initialScene: Scene(elements: <ExcalidrawElement>[textEl]),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          _wrap(
            SizedBox(
              width: 400,
              height: 300,
              child: Stack(
                children: <Widget>[
                  MiDrawTextOverlay(
                    controller: controller,
                    element: textEl,
                    viewportSize: const Size(400, 300),
                    onCommit: () {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.bySemanticsLabel('Text editor'), findsOneWidget);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('text contrast passes in both light and dark themes', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        for (final brightness in Brightness.values) {
          final controller = MiDrawController();
          await tester.pumpWidget(
            _wrap(
              SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    MiDrawZoomControls(
                      controller: controller,
                      showUndoRedo: true,
                    ),
                    const SizedBox(height: 12),
                    MiDrawMobileToolbar(
                      controller: controller,
                      showShortcutBadges: true,
                    ),
                    const SizedBox(height: 12),
                    MiDrawStylePanel(controller: controller, showText: true),
                    const SizedBox(height: 12),
                    MiDrawLibraryPanel(controller: controller),
                  ],
                ),
              ),
              brightness: brightness,
            ),
          );
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          controller.dispose();
        }
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
      'responsive overlays do not overflow on narrow mobile or desktop',
      (tester) async {
        final controller = MiDrawController(
          initialScene: Scene(
            elements: <ExcalidrawElement>[
              ExcalidrawRectangleElement(
                id: 'r1',
                x: 20,
                y: 20,
                width: 80,
                height: 60,
              ),
              ExcalidrawRectangleElement(
                id: 'r2',
                x: 140,
                y: 20,
                width: 80,
                height: 60,
              ),
            ],
          ),
        )..selectElements(const <String>['r1', 'r2']);
        addTearDown(controller.dispose);

        for (final viewport in const <Size>[Size(360, 640), Size(1280, 800)]) {
          tester.view.physicalSize = viewport;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            _wrap(
              MiDrawCanvas(
                controller: controller,
                config: const MiDrawConfig(showZoomControls: true),
              ),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
