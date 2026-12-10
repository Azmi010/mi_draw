import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

class _FixedRandom implements math.Random {
  var _counter = 500;

  @override
  int nextInt(int max) => (_counter++) % max;

  @override
  double nextDouble() => 0.5;

  @override
  bool nextBool() => false;
}

ExcalidrawRectangleElement _rect(
  String id, {
  double x = 100,
  double y = 100,
  double width = 120,
  double height = 80,
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: width,
  height: height,
  seed: 42,
  versionNonce: 10,
  roundness: Roundness(type: RoundnessType.adaptiveRadius.jsonValue),
);

ExcalidrawTextElement _text(
  String id, {
  String text = 'Hello',
  double x = 50,
  double y = 50,
}) => ExcalidrawTextElement(
  id: id,
  x: x,
  y: y,
  width: 60,
  height: 25,
  text: text,
  originalText: text,
  seed: 43,
  versionNonce: 11,
);

void main() {
  group('MiDrawController history integration (T2.27)', () {
    test('undoes and redoes add, style, text style, delete, duplicate, cut, paste, and background color', () {
      var now = 1000;
      final controller = MiDrawController(
        random: _FixedRandom(),
        clock: () => now += 100,
      );

      expect(controller.canUndo, isFalse);
      expect(controller.canRedo, isFalse);

      // 1. Add rectangle.
      final r1 = _rect('r1');
      controller.addElement(r1, select: true);
      expect(controller.scene.activeElements.length, 1);
      expect(controller.canUndo, isTrue);

      // 2. Style changes.
      controller
        ..setStrokeColor('#ff0000')
        ..setBackgroundColor('#00ff00')
        ..setFillStyle(FillStyle.hachure)
        ..setStrokeWidth(4)
        ..setStrokeStyle(StrokeStyle.dashed)
        ..setRoughness(2)
        ..setOpacity(50)
        ..setRoundness(null);

      final styled = controller.getElementById('r1')!;
      expect(styled.strokeColor, '#ff0000');
      expect(styled.backgroundColor, '#00ff00');
      expect(styled.opacity, 50);
      expect(styled.roundness, isNull);

      expect(controller.undo(), isTrue);
      expect(controller.getElementById('r1')!.roundness, isNotNull);
      expect(controller.undo(), isTrue);
      expect(controller.getElementById('r1')!.opacity, 100);
      expect(controller.redo(), isTrue);
      expect(controller.getElementById('r1')!.opacity, 50);

      // 3. Duplicate & Delete.
      final dupes = controller.duplicateSelectedElements();
      expect(dupes.length, 1);
      expect(controller.scene.activeElements.length, 2);
      expect(controller.undo(), isTrue);
      expect(controller.scene.activeElements.length, 1);

      // 4. Cut & Paste.
      controller.selectElement('r1');
      final cut = controller.cutSelectedElements();
      expect(cut, isNotNull);
      expect(controller.scene.activeElements, isEmpty);
      expect(controller.undo(), isTrue);
      expect(controller.scene.activeElements.length, 1);

      controller.pasteFromClipboardData(cut);
      expect(controller.scene.activeElements.length, 2);
      expect(controller.undo(), isTrue);
      expect(controller.scene.activeElements.length, 1);

      // 5. Text style changes.
      final t1 = _text('t1');
      controller
        ..addElement(t1, select: true)
        ..setFontFamily(6)
        ..setFontSize(32)
        ..setTextAlign(TextAlign.center);
      final styledText = controller.getElementById('t1')!;
      if (styledText is ExcalidrawTextElement) {
        expect(styledText.fontFamily, 6);
        expect(styledText.fontSize, 32);
        expect(styledText.textAlign, TextAlign.center);
      } else {
        fail('Expected ExcalidrawTextElement');
      }
      expect(controller.undo(), isTrue);
      final revertedText = controller.getElementById('t1')!;
      if (revertedText is ExcalidrawTextElement) {
        expect(revertedText.textAlign, TextAlign.left);
      } else {
        fail('Expected ExcalidrawTextElement');
      }

      // 6. View background color.
      controller.setViewBackgroundColor('#eeeeee');
      expect(controller.appState.viewBackgroundColor, '#eeeeee');
      expect(controller.undo(), isTrue);
      expect(controller.appState.viewBackgroundColor, '#ffffff');

      // 7. loadScene clears history.
      controller.loadScene(Scene());
      expect(controller.canUndo, isFalse);
      expect(controller.canRedo, isFalse);
    });

    test('undoes and redoes insertImage', () async {
      final controller = MiDrawController(
        random: _FixedRandom(),
        clock: () => 2000,
      );
      const svg =
          '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"/>';
      final inserted = await controller.insertImage(
        MiDrawPickedImage(
          mimeType: 'image/svg+xml',
          bytes: Uint8List.fromList(utf8.encode(svg)),
          width: 100,
          height: 100,
        ),
      );
      expect(inserted, isNotNull);
      expect(controller.scene.activeElements.length, 1);

      expect(controller.undo(), isTrue);
      expect(controller.scene.activeElements, isEmpty);

      expect(controller.redo(), isTrue);
      expect(controller.scene.activeElements.length, 1);
    });

    test('viewModeEnabled blocks undo and redo', () {
      final controller = MiDrawController(random: _FixedRandom())
        ..addElement(_rect('r1'))
        ..setViewMode(enabled: true);
      expect(controller.canUndo, isFalse);
      expect(controller.undo(), isFalse);
      expect(controller.scene.activeElements.length, 1);
    });
  });

  group('MiDrawCanvas gesture grouping (T2.27)', () {
    testWidgets(
      'drawing rectangle and moving across multiple ticks each produce 1 undo step',
      (tester) async {
        final controller = MiDrawController(
          random: _FixedRandom(),
          clock: () => 3000,
        )..setTool(MiDrawTool.rectangle);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: MiDrawCanvas(controller: controller),
              ),
            ),
          ),
        );
        await tester.pump();

        // Draw rectangle via multi-tick drag.
        final drawGesture = await tester.startGesture(
          const Offset(100, 100),
          kind: PointerDeviceKind.mouse,
        );
        await drawGesture.moveTo(const Offset(180, 140));
        await tester.pump();
        await drawGesture.moveTo(const Offset(240, 200));
        await tester.pump();
        await drawGesture.up();
        await tester.pump();

        expect(controller.scene.activeElements.length, 1);
        final drawn = controller.scene.activeElements.single;
        final startX = drawn.x;
        expect(controller.undoStackLength, 1);

        // Move rectangle across 3 move ticks (start on left border at (100, 125),
        // away from corner/edge resize handles) -> must collapse into 1 undo step.
        final moveGesture = await tester.startGesture(
          const Offset(100, 125),
          kind: PointerDeviceKind.mouse,
        );
        await moveGesture.moveTo(const Offset(130, 145));
        await tester.pump();
        await moveGesture.moveTo(const Offset(160, 165));
        await tester.pump();
        await moveGesture.moveTo(const Offset(200, 195));
        await tester.pump();
        await moveGesture.up();
        await tester.pump();

        final moved = controller.getElementById(drawn.id)!;
        expect(moved.x, closeTo(startX + 100, 0.01));
        expect(controller.undoStackLength, 2);

        // Single undo restores pre-move position.
        expect(controller.undo(), isTrue);
        expect(controller.getElementById(drawn.id)!.x, closeTo(startX, 0.01));

        // Next undo removes the drawn rectangle completely.
        expect(controller.undo(), isTrue);
        expect(controller.scene.activeElements, isEmpty);

        // Redo restores rectangle, next redo restores moved position.
        expect(controller.redo(), isTrue);
        expect(controller.scene.activeElements.length, 1);
        expect(controller.redo(), isTrue);
        expect(
          controller.getElementById(drawn.id)!.x,
          closeTo(startX + 100, 0.01),
        );
      },
    );

    testWidgets('resize and rotate gestures each collapse into 1 undo step', (
      tester,
    ) async {
      final controller =
          MiDrawController(
              initialScene: Scene(
                elements: <ExcalidrawElement>[
                  _rect('r1', x: 100, y: 100, width: 100, height: 100),
                ],
              ),
              random: _FixedRandom(),
              clock: () => 4000,
            )
            ..selectElement('r1')
            ..clearHistory();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: MiDrawCanvas(controller: controller),
            ),
          ),
        ),
      );
      await tester.pump();

      // Drag SE resize handle (~204, 204) across multiple ticks.
      final resizeGesture = await tester.startGesture(
        const Offset(204, 204),
        kind: PointerDeviceKind.mouse,
      );
      await resizeGesture.moveTo(const Offset(230, 230));
      await tester.pump();
      await resizeGesture.moveTo(const Offset(260, 250));
      await tester.pump();
      await resizeGesture.up();
      await tester.pump();

      expect(controller.getElementById('r1')!.width, greaterThan(140));
      expect(controller.undoStackLength, 1);

      expect(controller.undo(), isTrue);
      expect(controller.getElementById('r1')!.width, closeTo(100, 0.01));

      // Drag rotation handle (~150, 72) across multiple ticks.
      final rotateGesture = await tester.startGesture(
        const Offset(150, 72),
        kind: PointerDeviceKind.mouse,
      );
      await rotateGesture.moveTo(const Offset(190, 90));
      await tester.pump();
      await rotateGesture.moveTo(const Offset(220, 150));
      await tester.pump();
      await rotateGesture.up();
      await tester.pump();

      expect(controller.getElementById('r1')!.angle.abs(), greaterThan(0.2));
      expect(controller.undoStackLength, 1);

      expect(controller.undo(), isTrue);
      expect(controller.getElementById('r1')!.angle, closeTo(0, 1e-6));
    });

    testWidgets(
      'text creation + typing commits as 1 undo step, empty text commits 0',
      (tester) async {
        final controller = MiDrawController(
          random: _FixedRandom(),
          clock: () => 5000,
        )..setTool(MiDrawTool.text);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 800,
                height: 600,
                child: MiDrawCanvas(controller: controller),
              ),
            ),
          ),
        );
        await tester.pump();

        // Tap to create text element and type multiple edits.
        await tester.tapAt(const Offset(150, 150));
        await tester.pump();
        expect(controller.editingElementId, isNotNull);

        await tester.enterText(find.byType(EditableText), 'H');
        await tester.pump();
        await tester.enterText(find.byType(EditableText), 'Hello');
        await tester.pump();

        // Tap outside to commit text.
        await tester.tapAt(const Offset(400, 400));
        await tester.pump();

        expect(controller.editingElementId, isNull);
        expect(controller.scene.activeElements.length, 1);
        expect(
          (controller.scene.activeElements.single as ExcalidrawTextElement)
              .text,
          'Hello',
        );
        expect(controller.undoStackLength, 1);

        // Single undo removes the created text element.
        expect(controller.undo(), isTrue);
        expect(controller.scene.activeElements, isEmpty);
      },
    );

    testWidgets('Ctrl+Z and Ctrl+Shift+Z trigger undo and redo', (
      tester,
    ) async {
      final controller = MiDrawController(random: _FixedRandom())
        ..addElement(_rect('r1'), select: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: MiDrawCanvas(controller: controller, autofocus: true),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(controller.scene.activeElements, isEmpty);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(controller.scene.activeElements.length, 1);
    });
  });
}
