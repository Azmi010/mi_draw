import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('MiDrawTextPanel & MiDrawController (T2.22)', () {
    testWidgets('updates currentStyle when no text element is selected', (
      tester,
    ) async {
      final controller = MiDrawController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MiDrawTextPanel(controller: controller)),
        ),
      );

      await tester.tap(find.bySemanticsLabel('Font Lilita One'));
      await tester.pump();
      expect(controller.currentStyle.fontFamily, 7);

      await tester.tap(find.bySemanticsLabel('Font Comic Shanns'));
      await tester.pump();
      expect(controller.currentStyle.fontFamily, 8);

      await tester.tap(find.bySemanticsLabel('Font size XL'));
      await tester.pump();
      expect(controller.currentStyle.fontSize, 36);

      await tester.tap(find.bySemanticsLabel('Text align center'));
      await tester.pump();
      expect(controller.currentStyle.textAlign, TextAlign.center);
    });

    testWidgets(
      'immediately updates selected text elements, lineHeight, and bounds',
      (tester) async {
        var nowMs = 3000;
        final controller = MiDrawController(
          random: math.Random(11),
          clock: () => nowMs += 100,
          initialScene: Scene(
            elements: <ExcalidrawElement>[
              ExcalidrawTextElement(
                id: 't1',
                x: 20,
                y: 20,
                width: 80,
                height: 27,
                text: 'Hello mi_draw',
                originalText: 'Hello mi_draw',
                fontFamily: 6,
                lineHeight: 1.35,
                versionNonce: 10,
                updated: 500,
              ),
              ExcalidrawTextElement(
                id: 't2-locked',
                x: 20,
                y: 80,
                width: 60,
                height: 25,
                text: 'Locked',
                originalText: 'Locked',
                locked: true,
                versionNonce: 20,
                updated: 500,
              ),
              ExcalidrawRectangleElement(
                id: 'r1',
                x: 150,
                y: 20,
                width: 100,
                height: 60,
                versionNonce: 30,
                updated: 500,
              ),
            ],
          ),
        );
        addTearDown(controller.dispose);
        controller.selectElements(const <String>['t1', 't2-locked', 'r1']);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Stack(
                children: <Widget>[
                  Positioned.fill(child: MiDrawCanvas(controller: controller)),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: MiDrawTextPanel(controller: controller),
                  ),
                ],
              ),
            ),
          ),
        );

        final initialHeight = controller.getElementById('t1')!.height;

        await tester.tap(find.bySemanticsLabel('Font Lilita One'));
        await tester.pump();
        await tester.tap(find.bySemanticsLabel('Font size XL'));
        await tester.pump();
        await tester.tap(find.bySemanticsLabel('Text align right'));
        await tester.pump();

        final t1 = controller.getElementById('t1')! as ExcalidrawTextElement;
        expect(t1.fontFamily, 7);
        expect(t1.lineHeight, 1.15);
        expect(t1.fontSize, 36);
        expect(t1.textAlign, TextAlign.right);
        expect(t1.height, greaterThan(initialHeight));
        expect(t1.version, 4);
        expect(t1.versionNonce, isNot(10));
        expect(t1.updated, 3300);

        final locked =
            controller.getElementById('t2-locked')! as ExcalidrawTextElement;
        expect(locked.fontFamily, 5);
        expect(locked.fontSize, 20);
        expect(locked.textAlign, TextAlign.left);
        expect(locked.version, 1);

        final rect = controller.getElementById('r1')!;
        expect(rect.version, 1);
      },
    );

    testWidgets('shows Mixed and Fallback indicators accurately', (
      tester,
    ) async {
      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawTextElement(
              id: 't1',
              x: 0,
              y: 0,
              width: 50,
              height: 25,
              text: 'A',
              originalText: 'A',
            ),
            ExcalidrawTextElement(
              id: 't2',
              x: 0,
              y: 40,
              width: 50,
              height: 25,
              text: 'B',
              originalText: 'B',
              fontFamily: 6,
              fontSize: 28,
              textAlign: TextAlign.right,
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);
      controller.selectElement('t1');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MiDrawTextPanel(controller: controller)),
        ),
      );

      expect(find.text('Fallback (#5)'), findsOneWidget);

      controller.selectElements(const <String>['t1', 't2']);
      await tester.pump();
      expect(find.text('Mixed'), findsNWidgets(3));

      await tester.tap(find.bySemanticsLabel('Font Nunito'));
      await tester.pump();
      expect(
        (controller.getElementById('t1')! as ExcalidrawTextElement).fontFamily,
        6,
      );
      expect(find.text('Mixed'), findsNWidgets(2));
    });

    testWidgets('does not mutate in viewModeEnabled and validates fontSize', (
      tester,
    ) async {
      final controller = MiDrawController(
        initialEditorState: EditorState(viewModeEnabled: true),
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawTextElement(
              id: 't1',
              x: 0,
              y: 0,
              width: 50,
              height: 25,
              text: 'View',
              originalText: 'View',
              fontFamily: 6,
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);
      controller.selectElement('t1');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MiDrawTextPanel(controller: controller)),
        ),
      );

      await tester.tap(find.bySemanticsLabel('Font Comic Shanns'));
      await tester.pump();
      expect(
        (controller.getElementById('t1')! as ExcalidrawTextElement).fontFamily,
        6,
      );

      expect(() => controller.setFontSize(0), throwsArgumentError);
      expect(() => controller.setFontSize(-12), throwsArgumentError);
    });
  });
}
