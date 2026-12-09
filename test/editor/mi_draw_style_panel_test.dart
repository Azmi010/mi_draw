import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('MiDrawStylePanel & MiDrawController (T2.21)', () {
    testWidgets('updates currentStyle when no element is selected', (
      tester,
    ) async {
      final controller = MiDrawController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MiDrawStylePanel(
                controller: controller,
                showColors: false,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.bySemanticsLabel('Fill hachure'));
      await tester.pump();
      expect(controller.currentStyle.fillStyle, FillStyle.hachure);

      await tester.tap(find.bySemanticsLabel('Stroke width extra bold'));
      await tester.pump();
      expect(controller.currentStyle.strokeWidth, 4.0);

      await tester.tap(find.bySemanticsLabel('Stroke style dashed'));
      await tester.pump();
      expect(controller.currentStyle.strokeStyle, StrokeStyle.dashed);

      await tester.tap(find.bySemanticsLabel('Roughness cartoonist'));
      await tester.pump();
      expect(controller.currentStyle.roughness, 2.0);

      await tester.tap(find.bySemanticsLabel('Edges sharp'));
      await tester.pump();
      expect(controller.currentStyle.roundness, isNull);

      final slider = find.byType(Slider);
      await tester.drag(slider, const Offset(-100, 0));
      await tester.pump();
      expect(controller.currentStyle.opacity, lessThan(100));
    });

    testWidgets(
      'immediately updates unlocked selected elements and bumps version',
      (tester) async {
        var nowMs = 2000;
        final controller = MiDrawController(
          random: math.Random(7),
          clock: () => nowMs += 50,
          initialScene: Scene(
            elements: <ExcalidrawElement>[
              ExcalidrawRectangleElement(
                id: 'r1',
                x: 20,
                y: 20,
                width: 120,
                height: 80,
                backgroundColor: '#a5d8ff',
                roundness: Roundness(
                  type: RoundnessType.adaptiveRadius.jsonValue,
                ),
                versionNonce: 101,
                updated: 500,
              ),
              ExcalidrawRectangleElement(
                id: 'r2-locked',
                x: 160,
                y: 20,
                width: 120,
                height: 80,
                locked: true,
                versionNonce: 202,
                updated: 500,
              ),
            ],
          ),
        );
        addTearDown(controller.dispose);
        controller.selectElements(const <String>['r1', 'r2-locked']);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Stack(
                children: <Widget>[
                  Positioned.fill(child: MiDrawCanvas(controller: controller)),
                  Positioned(
                    top: 8,
                    left: 8,
                    bottom: 8,
                    child: SingleChildScrollView(
                      child: MiDrawStylePanel(controller: controller),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        await tester.ensureVisible(find.bySemanticsLabel('Fill cross-hatch'));
        await tester.tap(find.bySemanticsLabel('Fill cross-hatch'));
        await tester.pump();
        await tester.ensureVisible(find.bySemanticsLabel('Stroke width thin'));
        await tester.tap(find.bySemanticsLabel('Stroke width thin'));
        await tester.pump();
        await tester.ensureVisible(
          find.bySemanticsLabel('Stroke style dotted'),
        );
        await tester.tap(find.bySemanticsLabel('Stroke style dotted'));
        await tester.pump();
        await tester.ensureVisible(
          find.bySemanticsLabel('Roughness architect'),
        );
        await tester.tap(find.bySemanticsLabel('Roughness architect'));
        await tester.pump();
        await tester.ensureVisible(find.bySemanticsLabel('Edges sharp'));
        await tester.tap(find.bySemanticsLabel('Edges sharp'));
        await tester.pump();

        final r1 = controller.getElementById('r1')!;
        expect(r1.fillStyle, FillStyle.crossHatch);
        expect(r1.strokeWidth, 1.0);
        expect(r1.strokeStyle, StrokeStyle.dotted);
        expect(r1.roughness, 0.0);
        expect(r1.roundness, isNull);
        expect(r1.version, 6);
        expect(r1.versionNonce, isNot(101));
        expect(r1.updated, 2250);

        final locked = controller.getElementById('r2-locked')!;
        expect(locked.fillStyle, FillStyle.solid);
        expect(locked.strokeWidth, 2.0);
        expect(locked.strokeStyle, StrokeStyle.solid);
        expect(locked.roughness, 1.0);
        expect(locked.version, 1);

        controller.setOpacity(60);
        await tester.pump();
        expect(controller.getElementById('r1')!.opacity, 60);
        expect(controller.currentStyle.opacity, 60);
      },
    );

    testWidgets('shows Mixed when selected elements differ', (tester) async {
      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'r1',
              x: 0,
              y: 0,
              width: 50,
              height: 50,
              fillStyle: FillStyle.hachure,
              strokeWidth: 1,
              roughness: 0,
              opacity: 50,
            ),
            ExcalidrawRectangleElement(
              id: 'r2',
              x: 70,
              y: 0,
              width: 50,
              height: 50,
              strokeWidth: 4,
              strokeStyle: StrokeStyle.dashed,
              roughness: 2,
              roundness: Roundness(
                type: RoundnessType.adaptiveRadius.jsonValue,
              ),
              opacity: 90,
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);
      controller.selectElements(const <String>['r1', 'r2']);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MiDrawStylePanel(
                controller: controller,
                showColors: false,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Mixed'), findsNWidgets(6));

      await tester.tap(find.bySemanticsLabel('Fill zigzag'));
      await tester.pump();
      expect(controller.getElementById('r1')!.fillStyle, FillStyle.zigzag);
      expect(controller.getElementById('r2')!.fillStyle, FillStyle.zigzag);
      expect(find.text('Mixed'), findsNWidgets(5));
    });

    testWidgets('does not mutate in viewModeEnabled and validates bounds', (
      tester,
    ) async {
      final controller = MiDrawController(
        initialEditorState: EditorState(viewModeEnabled: true),
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'r1',
              x: 0,
              y: 0,
              width: 50,
              height: 50,
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);
      controller.selectElement('r1');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MiDrawStylePanel(
                controller: controller,
                showColors: false,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.bySemanticsLabel('Fill hachure'));
      await tester.pump();
      expect(controller.getElementById('r1')!.fillStyle, FillStyle.solid);

      expect(() => controller.setStrokeWidth(0), throwsArgumentError);
      expect(() => controller.setRoughness(-1), throwsArgumentError);

      controller
        ..setViewMode(enabled: false)
        ..setOpacity(150);
      expect(controller.currentStyle.opacity, 100);
      controller.setOpacity(-20);
      expect(controller.currentStyle.opacity, 0);
    });
  });
}
