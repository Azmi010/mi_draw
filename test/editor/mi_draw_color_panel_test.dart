import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('Color helpers (T2.20)', () {
    test('parseExcalidrawColor parses transparent and hex formats', () {
      expect(parseExcalidrawColor('transparent'), Colors.transparent);
      expect(parseExcalidrawColor('#1e1e1e'), const Color(0xff1e1e1e));
      expect(parseExcalidrawColor('#abc'), const Color(0xffaabbcc));
      expect(parseExcalidrawColor('#80ff0000'), const Color(0x80ff0000));
      expect(parseExcalidrawColor('invalid'), isNull);
    });

    test('normalizeExcalidrawColorInput normalizes valid colors', () {
      expect(normalizeExcalidrawColorInput(' TRANSPARENT '), 'transparent');
      expect(normalizeExcalidrawColorInput('E03131'), '#e03131');
      expect(normalizeExcalidrawColorInput('#ABC'), '#aabbcc');
      expect(normalizeExcalidrawColorInput('#80FF00AA'), '#80ff00aa');
      expect(normalizeExcalidrawColorInput('#12345'), isNull);
      expect(normalizeExcalidrawColorInput('not-a-color'), isNull);
    });
  });

  group('MiDrawColorPanel & MiDrawController style mutations (T2.20)', () {
    testWidgets('updates currentStyle when no element is selected', (
      tester,
    ) async {
      final controller = MiDrawController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MiDrawColorPanel(controller: controller)),
        ),
      );

      await tester.tap(find.bySemanticsLabel('Stroke color #e03131'));
      await tester.pump();
      expect(controller.currentStyle.strokeColor, '#e03131');

      await tester.tap(find.bySemanticsLabel('Background color #a5d8ff'));
      await tester.pump();
      expect(controller.currentStyle.backgroundColor, '#a5d8ff');
    });

    testWidgets(
      'immediately updates unlocked selected elements and bumps version',
      (tester) async {
        var nowMs = 1000;
        final controller = MiDrawController(
          random: math.Random(42),
          clock: () => nowMs += 100,
          initialScene: Scene(
            elements: <ExcalidrawElement>[
              ExcalidrawRectangleElement(
                id: 'r1',
                x: 10,
                y: 10,
                width: 100,
                height: 80,
                versionNonce: 111,
                updated: 500,
              ),
              ExcalidrawRectangleElement(
                id: 'r2-locked',
                x: 140,
                y: 10,
                width: 100,
                height: 80,
                locked: true,
                versionNonce: 222,
                updated: 500,
              ),
              ExcalidrawEllipseElement(
                id: 'e1-unselected',
                x: 10,
                y: 120,
                width: 80,
                height: 80,
                versionNonce: 333,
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
                    child: MiDrawColorPanel(controller: controller),
                  ),
                ],
              ),
            ),
          ),
        );

        await tester.tap(find.bySemanticsLabel('Stroke color #1971c2'));
        await tester.pump();

        final r1AfterStroke = controller.getElementById('r1')!;
        expect(r1AfterStroke.strokeColor, '#1971c2');
        expect(r1AfterStroke.version, 2);
        expect(r1AfterStroke.versionNonce, isNot(111));
        expect(r1AfterStroke.updated, 1100);

        final locked = controller.getElementById('r2-locked')!;
        expect(locked.strokeColor, '#1e1e1e');
        expect(locked.version, 1);

        final unselected = controller.getElementById('e1-unselected')!;
        expect(unselected.strokeColor, '#1e1e1e');
        expect(unselected.version, 1);

        await tester.tap(find.bySemanticsLabel('Background color #b2f2bb'));
        await tester.pump();

        final r1AfterBg = controller.getElementById('r1')!;
        expect(r1AfterBg.backgroundColor, '#b2f2bb');
        expect(r1AfterBg.version, 3);
        expect(controller.currentStyle.strokeColor, '#1971c2');
        expect(controller.currentStyle.backgroundColor, '#b2f2bb');
      },
    );

    testWidgets('shows Mixed when selected elements have different colors', (
      tester,
    ) async {
      final controller = MiDrawController(
        initialScene: Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'r1',
              x: 0,
              y: 0,
              width: 50,
              height: 50,
              strokeColor: '#e03131',
              backgroundColor: '#ffc9c9',
            ),
            ExcalidrawRectangleElement(
              id: 'r2',
              x: 60,
              y: 0,
              width: 50,
              height: 50,
              strokeColor: '#1971c2',
              backgroundColor: '#a5d8ff',
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);
      controller.selectElements(const <String>['r1', 'r2']);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MiDrawColorPanel(controller: controller)),
        ),
      );

      expect(find.text('Mixed'), findsNWidgets(2));

      await tester.tap(find.bySemanticsLabel('Stroke color #2f9e44'));
      await tester.pump();
      expect(controller.getElementById('r1')!.strokeColor, '#2f9e44');
      expect(controller.getElementById('r2')!.strokeColor, '#2f9e44');
      expect(find.text('Mixed'), findsOneWidget);
    });

    testWidgets('supports custom hex input for stroke and background', (
      tester,
    ) async {
      final controller = MiDrawController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MiDrawColorPanel(controller: controller)),
        ),
      );

      await tester.enterText(find.byType(TextField), 'xyz');
      await tester.tap(find.byIcon(Icons.check));
      await tester.pumpAndSettle();
      expect(find.text('Hex invalid'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '#123abc');
      await tester.tap(find.byIcon(Icons.check));
      await tester.pumpAndSettle();
      expect(controller.currentStyle.strokeColor, '#123abc');
      expect(find.text('Hex invalid'), findsNothing);

      await tester.tap(find.text('B'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'ffeedd');
      await tester.tap(find.byIcon(Icons.check));
      await tester.pump();
      expect(controller.currentStyle.backgroundColor, '#ffeedd');
    });

    testWidgets('does not mutate in viewModeEnabled', (tester) async {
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
          home: Scaffold(body: MiDrawColorPanel(controller: controller)),
        ),
      );

      await tester.tap(find.bySemanticsLabel('Stroke color #e03131'));
      await tester.pump();
      expect(controller.getElementById('r1')!.strokeColor, '#1e1e1e');
      expect(controller.currentStyle.strokeColor, '#1e1e1e');
    });
  });
}
