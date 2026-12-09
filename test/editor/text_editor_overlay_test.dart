import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

Widget _buildCanvasApp({
  required MiDrawController controller,
  double width = 500,
  double height = 400,
  EdgeInsets viewInsets = EdgeInsets.zero,
  math.Random? random,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(size: Size(width, height), viewInsets: viewInsets),
    child: Scaffold(
      body: SizedBox(
        width: width,
        height: height,
        child: MiDrawCanvas(
          controller: controller,
          random: random ?? math.Random(42),
          autofocus: true,
        ),
      ),
    ),
  ),
);

void main() {
  group('MiDrawTextOverlay (T2.17)', () {
    test('buildOverlayTransform matches viewport sceneToScreen with zoom and rotation', () {
      final element = ExcalidrawTextElement(
        id: 't1',
        text: 'Hello\nWorld',
        x: 100,
        y: 80,
        width: 120,
        height: 50,
        angle: math.pi / 6,
      );
      const viewport = SceneViewport(
        scrollX: -20,
        scrollY: 15,
        zoom: 1.5,
        width: 500,
        height: 400,
      );

      final matrix = MiDrawTextOverlay.buildOverlayTransform(element, viewport);

      // Local center (width/2, height/2) should remain invariant under rotation
      // and map directly to sceneToViewport(elementCenter).
      final transformedCenter = MatrixUtils.transformPoint(
        matrix,
        Offset(element.width / 2, element.height / 2),
      );
      final expectedCenter = viewport.sceneToViewport(
        Point2D(element.x + element.width / 2, element.y + element.height / 2),
      );

      expect(transformedCenter.dx, closeTo(expectedCenter.x, 1e-6));
      expect(transformedCenter.dy, closeTo(expectedCenter.y, 1e-6));

      // Local top-left (0, 0) rotated around center by angle, scaled by zoom.
      final transformedTopLeft = MatrixUtils.transformPoint(
        matrix,
        Offset.zero,
      );
      final dx = -element.width / 2;
      final dy = -element.height / 2;
      final cosA = math.cos(element.angle);
      final sinA = math.sin(element.angle);
      final expectedSceneTL = Point2D(
        element.x + element.width / 2 + dx * cosA - dy * sinA,
        element.y + element.height / 2 + dx * sinA + dy * cosA,
      );
      final expectedScreenTL = viewport.sceneToViewport(expectedSceneTL);

      expect(transformedTopLeft.dx, closeTo(expectedScreenTL.x, 1e-6));
      expect(transformedTopLeft.dy, closeTo(expectedScreenTL.y, 1e-6));
    });

    testWidgets(
      'creates text with text tool, syncs EditableText, and commits on Escape',
      (tester) async {
        final controller = MiDrawController(random: math.Random(1));
        addTearDown(controller.dispose);
        controller.setTool(MiDrawTool.text);

        await tester.pumpWidget(_buildCanvasApp(controller: controller));

        await tester.tapAt(const Offset(120, 100));
        await tester.pumpAndSettle();

        expect(controller.editingElementId, isNotNull);
        expect(controller.scene.activeElements, hasLength(1));
        expect(find.byType(MiDrawTextOverlay), findsOneWidget);
        expect(find.byType(EditableText), findsOneWidget);

        final editable = tester.widget<EditableText>(find.byType(EditableText));
        expect(editable.strutStyle.height, 0.0);
        expect(editable.scrollPhysics, isA<NeverScrollableScrollPhysics>());
        expect(
          editable.style.leadingDistribution,
          TextLeadingDistribution.even,
        );

        await tester.enterText(find.byType(EditableText), 'Halo Dunia');
        await tester.pump();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        expect(controller.editingElementId, isNull);
        expect(find.byType(MiDrawTextOverlay), findsNothing);
        expect(controller.activeTool, MiDrawTool.selection);

        final saved =
            controller.scene.activeElements.single as ExcalidrawTextElement;
        expect(saved.text, 'Halo Dunia');
        expect(saved.originalText, 'Halo Dunia');
        expect(saved.width, greaterThan(60));
        expect(saved.height, closeTo(25, 1e-6));
        expect(saved.version, greaterThan(1));
      },
    );

    testWidgets('discards empty text element on commit', (tester) async {
      final controller = MiDrawController(random: math.Random(2));
      addTearDown(controller.dispose);
      controller.setTool(MiDrawTool.text);

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      await tester.tapAt(const Offset(100, 100));
      await tester.pumpAndSettle();
      expect(controller.scene.activeElements, hasLength(1));

      // Tap outside without typing any text.
      await tester.tapAt(const Offset(350, 300));
      await tester.pumpAndSettle();

      expect(controller.editingElementId, isNull);
      expect(controller.scene.activeElements, isEmpty);
    });

    testWidgets('double-tap in selection tool edits existing rotated text', (
      tester,
    ) async {
      final textEl = ExcalidrawTextElement(
        id: 't_rot',
        text: 'Initial',
        x: 120,
        y: 120,
        width: 100,
        height: 25,
        angle: -0.35,
      );
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[textEl]),
        random: math.Random(3),
      );
      addTearDown(controller.dispose);
      controller.viewportController.setViewport(
        const SceneViewport(scrollX: 20, scrollY: 10, zoom: 1.5),
      );

      await tester.pumpWidget(_buildCanvasApp(controller: controller));

      final center = controller.viewport.sceneToViewport(
        Point2D(textEl.x + textEl.width / 2, textEl.y + textEl.height / 2),
      );
      final tapPos = Offset(center.x, center.y);

      final tap1 = await tester.startGesture(
        tapPos,
        kind: PointerDeviceKind.mouse,
      );
      await tap1.up();
      await tester.pump(const Duration(milliseconds: 50));
      final tap2 = await tester.startGesture(
        tapPos,
        kind: PointerDeviceKind.mouse,
      );
      await tap2.up();
      await tester.pumpAndSettle();

      expect(controller.editingElementId, 't_rot');
      expect(find.byType(MiDrawTextOverlay), findsOneWidget);

      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.cursorWidth, closeTo(2.0 / 1.5, 1e-6));

      await tester.enterText(find.byType(EditableText), 'Updated\nLine 2');
      await tester.pump();

      // Tap outside to commit.
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      expect(controller.editingElementId, isNull);
      final updated =
          controller.getElementById('t_rot')! as ExcalidrawTextElement;
      expect(updated.text, 'Updated\nLine 2');
    });

    testWidgets(
      'triggers keyboard avoidance on viewInsets and viewport shrink, and restores pan',
      (tester) async {
        final bottomText = ExcalidrawTextElement(
          id: 't_bottom',
          text: 'Bottom text',
          x: 80,
          y: 340,
          width: 140,
          height: 30,
        );
        final controller = MiDrawController(
          initialScene: Scene(elements: <ExcalidrawElement>[bottomText]),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(_buildCanvasApp(controller: controller));
        controller.setEditingElement('t_bottom');
        await tester.pumpAndSettle();

        final initialScrollY = controller.viewport.scrollY;

        // Simulate Scaffold body shrinking when soft keyboard opens.
        await tester.pumpWidget(
          _buildCanvasApp(controller: controller, height: 220),
        );
        await tester.pumpAndSettle();

        expect(controller.viewport.scrollY, lessThan(initialScrollY));

        // Simulate keyboard closing (viewport height recovers).
        await tester.pumpWidget(
          _buildCanvasApp(controller: controller, height: 400),
        );
        await tester.pumpAndSettle();

        expect(controller.viewport.scrollY, closeTo(initialScrollY, 1.0));
      },
    );

    testWidgets(
      'preserves active IME composing range without rewriting value',
      (tester) async {
        final textEl = ExcalidrawTextElement(
          id: 't_ime',
          x: 50,
          y: 50,
          width: 120,
          height: 25,
        );
        final controller = MiDrawController(
          initialScene: Scene(elements: <ExcalidrawElement>[textEl]),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(_buildCanvasApp(controller: controller));
        controller.setEditingElement('t_ime');
        await tester.pumpAndSettle();

        final overlayState = tester.state<MiDrawTextOverlayState>(
          find.byType(MiDrawTextOverlay),
        );
        overlayState.textController.value = const TextEditingValue(
          text: 'ni',
          selection: TextSelection.collapsed(offset: 2),
          composing: TextRange(start: 0, end: 2),
        );
        await tester.pump();

        expect(
          overlayState.textController.value.composing,
          const TextRange(start: 0, end: 2),
        );
      },
    );

    testWidgets(
      'horizontal resize on wrapped text updates height immediately when unwrapping',
      (tester) async {
        final wrappedText = ExcalidrawTextElement(
          id: 't_wrap',
          text: 'aku suka makan',
          x: 50,
          y: 100,
          width: 100,
          height: 75,
          autoResize: false,
        );
        final controller = MiDrawController(
          initialScene: Scene(elements: <ExcalidrawElement>[wrappedText]),
        );
        addTearDown(controller.dispose);
        controller.selectElement('t_wrap');

        await tester.pumpWidget(_buildCanvasApp(controller: controller));

        // Drag the east (right) handle wider to 360px so text fits on 1 line.
        final eastHandlePos = Offset(
          wrappedText.x + wrappedText.width,
          wrappedText.y + wrappedText.height / 2,
        );
        final drag = await tester.startGesture(
          eastHandlePos,
          kind: PointerDeviceKind.mouse,
        );
        await drag.moveTo(Offset(wrappedText.x + 360, eastHandlePos.dy));
        await tester.pump();
        await drag.up();
        await tester.pumpAndSettle();

        final updated =
            controller.getElementById('t_wrap')! as ExcalidrawTextElement;
        expect(updated.autoResize, isFalse);
        expect(updated.width, closeTo(360, 2));
        expect(updated.height, closeTo(25, 1e-6));
      },
    );
  });

  group('Text autoResize and wrap (T2.18)', () {
    test('measureTextBounds matches analytical height and exact width without slack', () {
      for (final entry in <int, double>{6: 1.35, 7: 1.15, 8: 1.25}.entries) {
        final fontFamily = entry.key;
        final lineHeight = entry.value;
        final element = ExcalidrawTextElement(
          id: 't_$fontFamily',
          x: 10,
          y: 20,
          width: 24,
          height: 20 * lineHeight,
          fontFamily: fontFamily,
          lineHeight: lineHeight,
        );

        final single = MiDrawTextOverlay.measureTextBounds(element, 'Hello');
        expect(single.height, closeTo(20 * lineHeight, 1e-6));
        expect(single.width, greaterThan(24));

        final trailing = MiDrawTextOverlay.measureTextBounds(
          element,
          'Hello\n\n',
        );
        expect(trailing.height, closeTo(3 * 20 * lineHeight, 1e-6));
      }
    });

    testWidgets(
      'autoResize preserves center and right anchors while expanding width',
      (tester) async {
        final centerEl = ExcalidrawTextElement(
          id: 't_center',
          text: 'Hi',
          x: 190,
          y: 80,
          width: 20,
          height: 25,
          textAlign: TextAlign.center,
        );
        final rightEl = ExcalidrawTextElement(
          id: 't_right',
          text: 'Hi',
          x: 280,
          y: 160,
          width: 20,
          height: 25,
          textAlign: TextAlign.right,
        );
        final controller = MiDrawController(
          initialScene: Scene(elements: <ExcalidrawElement>[centerEl, rightEl]),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(_buildCanvasApp(controller: controller));

        // 1. Center-aligned edit keeps centerX == 200.
        controller.setEditingElement('t_center');
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText), 'Hello Center');
        await tester.pump();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        final updatedCenter =
            controller.getElementById('t_center')! as ExcalidrawTextElement;
        expect(updatedCenter.width, greaterThan(80));
        expect(updatedCenter.x + updatedCenter.width / 2, closeTo(200, 1e-6));

        // 2. Right-aligned edit keeps rightX == 300.
        controller.setEditingElement('t_right');
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText), 'Hello Right');
        await tester.pump();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        final updatedRight =
            controller.getElementById('t_right')! as ExcalidrawTextElement;
        expect(updatedRight.width, greaterThan(80));
        expect(updatedRight.x + updatedRight.width, closeTo(300, 1e-6));
      },
    );

    testWidgets(
      'fixed-width text wraps vertically without changing width or drifting scroll',
      (tester) async {
        final fixedEl = ExcalidrawTextElement(
          id: 't_fixed',
          text: 'Hi',
          x: 40,
          y: 60,
          width: 90,
          height: 25,
          autoResize: false,
        );
        final controller = MiDrawController(
          initialScene: Scene(elements: <ExcalidrawElement>[fixedEl]),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(_buildCanvasApp(controller: controller));
        controller.setEditingElement('t_fixed');
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(EditableText),
          'Word one two three four five six',
        );
        await tester.pump();

        final editable = tester.widget<EditableText>(find.byType(EditableText));
        expect(editable.scrollController!.offset, 0.0);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        final updated =
            controller.getElementById('t_fixed')! as ExcalidrawTextElement;
        expect(updated.width, 90);
        expect(updated.height, greaterThanOrEqualTo(50));
        expect(updated.height % 25, closeTo(0, 1e-6));
      },
    );
  });

  group('IME, Indonesian keyboard, and CJK input (T2.19)', () {
    testWidgets(
      'handles Indonesian predictive composing and UTF-16 surrogate emoji via TextInputClient',
      (tester) async {
        final controller = MiDrawController(random: math.Random(10));
        addTearDown(controller.dispose);
        controller.setTool(MiDrawTool.text);

        await tester.pumpWidget(_buildCanvasApp(controller: controller));
        await tester.tapAt(const Offset(80, 100));
        await tester.pumpAndSettle();

        // Simulate predictive/swipe composing on Indonesian keyboard.
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: 'selam',
            selection: TextSelection.collapsed(offset: 5),
            composing: TextRange(start: 0, end: 5),
          ),
        );
        await tester.pump();

        final overlayState = tester.state<MiDrawTextOverlayState>(
          find.byType(MiDrawTextOverlay),
        );
        expect(
          overlayState.textController.value.composing,
          const TextRange(start: 0, end: 5),
        );

        // Commit predictive word + multiline + UTF-16 surrogate emoji.
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: 'selamat pagi\nKalimantan 👻😑🤲',
            selection: TextSelection.collapsed(offset: 29),
          ),
        );
        await tester.pump();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        final saved =
            controller.scene.activeElements.single as ExcalidrawTextElement;
        expect(saved.text, 'selamat pagi\nKalimantan 👻😑🤲');
        expect(saved.height, closeTo(2 * 20 * 1.25, 1e-6));
      },
    );

    testWidgets(
      'preserves Pinyin, Japanese Kana, and Korean Hangul IME composing and commits cleanly',
      (tester) async {
        final controller = MiDrawController(random: math.Random(11));
        addTearDown(controller.dispose);
        controller.setTool(MiDrawTool.text);

        await tester.pumpWidget(_buildCanvasApp(controller: controller));
        await tester.tapAt(const Offset(60, 80));
        await tester.pumpAndSettle();

        final overlayState = tester.state<MiDrawTextOverlayState>(
          find.byType(MiDrawTextOverlay),
        );

        // 1. Chinese Pinyin composing -> committed Hanzi.
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: 'nihao',
            selection: TextSelection.collapsed(offset: 5),
            composing: TextRange(start: 0, end: 5),
          ),
        );
        await tester.pump();
        expect(
          overlayState.textController.value.composing,
          const TextRange(start: 0, end: 5),
        );

        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: '你好 ',
            selection: TextSelection.collapsed(offset: 3),
          ),
        );
        await tester.pump();

        // 2. Japanese Kana composing -> Kanji.
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: '你好 にほんご',
            selection: TextSelection.collapsed(offset: 7),
            composing: TextRange(start: 3, end: 7),
          ),
        );
        await tester.pump();
        expect(
          overlayState.textController.value.composing,
          const TextRange(start: 3, end: 7),
        );

        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: '你好 日本語 ',
            selection: TextSelection.collapsed(offset: 7),
          ),
        );
        await tester.pump();

        // 3. Korean Hangul active syllable composing when tapping outside to commit.
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: '你好 日本語 한국어',
            selection: TextSelection.collapsed(offset: 10),
            composing: TextRange(start: 9, end: 10),
          ),
        );
        await tester.pump();
        expect(
          overlayState.textController.value.composing,
          const TextRange(start: 9, end: 10),
        );

        // Tap outside while Hangul syllable is still composing.
        await tester.tapAt(const Offset(400, 350));
        await tester.pumpAndSettle();

        expect(controller.editingElementId, isNull);
        final saved =
            controller.scene.activeElements.single as ExcalidrawTextElement;
        expect(saved.text, '你好 日本語 한국어');
        expect(saved.width, greaterThan(60));
      },
    );

    testWidgets(
      'tapping inside active text overlay moves cursor without exiting editor',
      (tester) async {
        final textEl = ExcalidrawTextElement(
          id: 't_cursor',
          text: 'Hello World',
          x: 60,
          y: 100,
          width: 140,
          height: 25,
        );
        final controller = MiDrawController(
          initialScene: Scene(elements: <ExcalidrawElement>[textEl]),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(_buildCanvasApp(controller: controller));
        controller.setEditingElement('t_cursor');
        await tester.pumpAndSettle();

        final overlayState = tester.state<MiDrawTextOverlayState>(
          find.byType(MiDrawTextOverlay),
        );
        expect(overlayState.textController.selection.baseOffset, 11);

        // Tap near the start of the text inside the overlay.
        await tester.tapAt(const Offset(64, 112));
        await tester.pumpAndSettle();

        expect(controller.editingElementId, 't_cursor');
        expect(find.byType(MiDrawTextOverlay), findsOneWidget);
        expect(overlayState.textController.selection.baseOffset, lessThan(5));
      },
    );
  });
}
