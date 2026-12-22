import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

ExcalidrawRectangleElement _rect(
  String id, {
  double x = 20,
  double y = 20,
  bool locked = false,
  String? link,
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: 100,
  height: 80,
  backgroundColor: '#a5d8ff',
  locked: locked,
  link: link,
);

void main() {
  group('Lock & link helpers (T3.10)', () {
    test('normalizeElementLink and isSafeLinkUrl enforce safe URLs', () {
      expect(normalizeElementLink(null), isNull);
      expect(normalizeElementLink('   '), isNull);
      expect(
        normalizeElementLink('https://example.com/docs'),
        equals('https://example.com/docs'),
      );
      expect(
        normalizeElementLink('example.com'),
        equals('https://example.com'),
      );
      expect(
        normalizeElementLink('mailto:dev@example.com'),
        equals('mailto:dev@example.com'),
      );
      expect(normalizeElementLink('/local'), equals('/local'));
      expect(normalizeElementLink('#section'), equals('#section'));

      // Blocked dangerous schemes.
      expect(normalizeElementLink('javascript:alert(1)'), isNull);
      expect(normalizeElementLink('vbscript:msgbox(1)'), isNull);
      expect(normalizeElementLink('data:text/html,hi'), isNull);
      expect(isSafeLinkUrl('javascript:alert(1)'), isFalse);
      expect(isSafeLinkUrl('https://excalidraw.com'), isTrue);
    });

    test(
      'locking blocks mutations, deleting, and link edits; undo restores',
      () {
        final controller = MiDrawController(
          initialScene: Scene(elements: <ExcalidrawElement>[_rect('r1')]),
        )..selectElement('r1');

        expect(controller.areSelectedElementsLocked, isFalse);
        expect(controller.lockSelectedElements(), equals(<String>{'r1'}));
        expect(controller.areSelectedElementsLocked, isTrue);

        // Mutations are blocked while locked.
        controller.moveSelectedElements(dx: 50, dy: 50);
        expect(controller.getElementById('r1')!.x, equals(20));
        expect(
          controller.setStrokeColor('#ff0000').single.strokeColor,
          '#1e1e1e',
        );
        expect(controller.deleteSelectedElements(), isEmpty);
        expect(controller.setElementLink('r1', 'https://example.com'), isNull);

        // Unlock restores mutability.
        expect(controller.toggleLockSelectedElements(), equals(<String>{'r1'}));
        expect(controller.areSelectedElementsLocked, isFalse);

        controller.moveSelectedElements(dx: 50, dy: 50);
        expect(controller.getElementById('r1')!.x, equals(70));

        // Undo move -> undo unlock -> undo lock.
        expect(controller.undo(), isTrue);
        expect(controller.getElementById('r1')!.x, equals(20));
        expect(controller.undo(), isTrue);
        expect(controller.areSelectedElementsLocked, isTrue);
        expect(controller.undo(), isTrue);
        expect(controller.areSelectedElementsLocked, isFalse);
      },
    );

    test('setElementLink persists in JSON round-trip and SVG export', () {
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[_rect('r1')]),
      )..setElementLink('r1', 'excalidraw.com');

      expect(
        controller.getElementById('r1')!.link,
        equals('https://excalidraw.com'),
      );

      final svg = controller.exportSvg();
      expect(svg, contains('<a href="https://excalidraw.com"'));
      expect(svg, contains('</a>'));

      final reloaded = MiDrawController()..loadFromJson(controller.toJson());
      expect(
        reloaded.getElementById('r1')!.link,
        equals('https://excalidraw.com'),
      );

      // Clearing link removes <a> tag.
      controller.setElementLink('r1', '');
      expect(controller.getElementById('r1')!.link, isNull);
      expect(controller.exportSvg(), isNot(contains('<a href=')));
    });

    test('fixtures 20 and 21 load and preserve locked/link metadata', () {
      final f20 = File(
        'test/fixtures/20_deleted_and_locked_elements.excalidraw',
      );
      if (f20.existsSync()) {
        final c = MiDrawController()..loadFromJson(f20.readAsStringSync());
        expect(c.scene.activeElements.any((e) => e.locked), isTrue);
      }

      final f21 = File('test/fixtures/21_links_and_custom_data.excalidraw');
      if (f21.existsSync()) {
        final c = MiDrawController()..loadFromJson(f21.readAsStringSync());
        final linked = c.scene.activeElements.where((e) => e.link != null);
        expect(linked, isNotEmpty);
        expect(c.exportSvg(), contains('<a href='));
      }
    });

    testWidgets('Ctrl+Shift+L toggles lock on selected element', (
      WidgetTester tester,
    ) async {
      final controller = MiDrawController(
        initialScene: Scene(elements: <ExcalidrawElement>[_rect('r1')]),
      );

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

      controller.selectElement('r1');
      await tester.pump();

      // Lock with Ctrl+Shift+L.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(controller.areSelectedElementsLocked, isTrue);

      // Unlock with Ctrl+Shift+L again.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(controller.areSelectedElementsLocked, isFalse);
    });
  });
}
