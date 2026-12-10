import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

Future<void> _pressKey(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool control = false,
  bool shift = false,
}) async {
  if (control) {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  }
  if (shift) {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  }
  await tester.sendKeyDownEvent(key);
  await tester.sendKeyUpEvent(key);
  if (shift) {
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  }
  if (control) {
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  }
  await tester.pump();
}

ExcalidrawRectangleElement _rect(String id, {double x = 100, double y = 100}) =>
    ExcalidrawRectangleElement(
      id: id,
      x: x,
      y: y,
      width: 80,
      height: 60,
      versionNonce: 1,
    );

void main() {
  group('Desktop keyboard shortcuts (T2.29)', () {
    testWidgets('single-key tool shortcuts, Q lock, and Escape work', (
      tester,
    ) async {
      final controller = MiDrawController()..addElement(_rect('r1'));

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

      final cases = <(LogicalKeyboardKey, MiDrawTool)>[
        (LogicalKeyboardKey.keyH, MiDrawTool.hand),
        (LogicalKeyboardKey.keyV, MiDrawTool.selection),
        (LogicalKeyboardKey.keyR, MiDrawTool.rectangle),
        (LogicalKeyboardKey.keyD, MiDrawTool.diamond),
        (LogicalKeyboardKey.keyO, MiDrawTool.ellipse),
        (LogicalKeyboardKey.keyA, MiDrawTool.arrow),
        (LogicalKeyboardKey.keyL, MiDrawTool.line),
        (LogicalKeyboardKey.keyP, MiDrawTool.freedraw),
        (LogicalKeyboardKey.keyT, MiDrawTool.text),
        (LogicalKeyboardKey.digit9, MiDrawTool.image),
        (LogicalKeyboardKey.digit2, MiDrawTool.rectangle),
        (LogicalKeyboardKey.digit1, MiDrawTool.selection),
      ];

      for (final (key, expectedTool) in cases) {
        await _pressKey(tester, key);
        expect(controller.activeTool, expectedTool);
      }

      // Q toggles tool lock.
      expect(controller.isToolLocked, isFalse);
      await _pressKey(tester, LogicalKeyboardKey.keyQ);
      expect(controller.isToolLocked, isTrue);

      // Escape clears selection first, then returns non-selection tool to selection.
      controller
        ..setTool(MiDrawTool.rectangle)
        ..selectElement('r1');
      await tester.pump();
      expect(controller.hasSelection, isTrue);

      await _pressKey(tester, LogicalKeyboardKey.escape);
      expect(controller.hasSelection, isFalse);
      expect(controller.activeTool, MiDrawTool.rectangle);

      await _pressKey(tester, LogicalKeyboardKey.escape);
      expect(controller.activeTool, MiDrawTool.selection);
    });

    testWidgets('Ctrl+A selects all, arrow keys nudge 1px or 10px with Shift', (
      tester,
    ) async {
      final controller = MiDrawController()
        ..addElement(_rect('r1'))
        ..addElement(_rect('r2', x: 250, y: 200));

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

      await _pressKey(tester, LogicalKeyboardKey.keyA, control: true);
      expect(controller.selectedElementIds, <String>{'r1', 'r2'});

      // Nudge right by 1, down by 1.
      await _pressKey(tester, LogicalKeyboardKey.arrowRight);
      await _pressKey(tester, LogicalKeyboardKey.arrowDown);
      expect(controller.getElementById('r1')!.x, 101);
      expect(controller.getElementById('r1')!.y, 101);

      // Shift+ArrowLeft nudges by 10.
      await _pressKey(tester, LogicalKeyboardKey.arrowLeft, shift: true);
      expect(controller.getElementById('r1')!.x, 91);

      // Ctrl+Z undoes last nudge.
      await _pressKey(tester, LogicalKeyboardKey.keyZ, control: true);
      expect(controller.getElementById('r1')!.x, 101);
    });

    testWidgets('Enter on selected text element enters inline editing', (
      tester,
    ) async {
      final textEl = ExcalidrawTextElement(
        id: 't1',
        x: 100,
        y: 100,
        width: 80,
        height: 24,
        text: 'Hello',
        originalText: 'Hello',
      );
      final controller = MiDrawController()..addElement(textEl, select: true);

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

      await _pressKey(tester, LogicalKeyboardKey.enter);
      expect(controller.editingElementId, 't1');
    });

    testWidgets(
      'zoom shortcuts work even in viewModeEnabled while edit shortcuts are blocked',
      (tester) async {
        final controller = MiDrawController()
          ..addElement(_rect('r1', x: 300, y: 300))
          ..setViewMode(enabled: true);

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

        // Zoom in -> > 1.0
        await _pressKey(tester, LogicalKeyboardKey.equal, control: true);
        expect(controller.viewport.zoom, greaterThan(1.0));

        // Reset zoom -> 1.0
        await _pressKey(tester, LogicalKeyboardKey.digit0, control: true);
        expect(controller.viewport.zoom, closeTo(1.0, 1e-6));

        // Zoom out -> < 1.0
        await _pressKey(tester, LogicalKeyboardKey.minus, control: true);
        expect(controller.viewport.zoom, lessThan(1.0));

        // Shift+1 fits to content
        await _pressKey(tester, LogicalKeyboardKey.digit1, shift: true);
        expect(controller.viewport.zoom, greaterThan(0));

        // Editing shortcut R is ignored in viewModeEnabled
        await _pressKey(tester, LogicalKeyboardKey.keyR);
        expect(controller.activeTool, MiDrawTool.selection);
      },
    );
  });
}
