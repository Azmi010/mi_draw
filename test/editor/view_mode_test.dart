import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

ExcalidrawRectangleElement _rect({
  required String id,
  double x = 20,
  double y = 30,
  int version = 1,
  int versionNonce = 10,
  String index = 'a0',
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: 100,
  height: 60,
  seed: 42,
  version: version,
  versionNonce: versionNonce,
  index: index,
  updated: 1000,
);

void main() {
  group('View-only mode (T4.08 / FR-12)', () {
    test('enabling viewMode clears selection/editing and switches drawing '
        'tools to hand', () {
      final controller = MiDrawController();
      addTearDown(controller.dispose);

      controller
        ..addElement(_rect(id: 'r1'))
        ..selectElement('r1')
        ..setTool(MiDrawTool.rectangle);

      expect(controller.selectedElementIds, contains('r1'));
      expect(controller.activeTool, MiDrawTool.rectangle);

      controller.setViewMode(enabled: true);

      expect(controller.viewModeEnabled, isTrue);
      expect(controller.selectedElementIds, isEmpty);
      expect(controller.selectedGroupIds, isEmpty);
      expect(controller.editingGroupId, isNull);
      expect(controller.editingElementId, isNull);
      expect(controller.activeTool, MiDrawTool.hand);

      // Drawing tools and eraser are ignored while in view mode.
      controller.setTool(MiDrawTool.ellipse);
      expect(controller.activeTool, MiDrawTool.hand);
      controller.setTool(MiDrawTool.eraser);
      expect(controller.activeTool, MiDrawTool.hand);

      // Selection tool remains selectable for inspection if desired.
      controller.setTool(MiDrawTool.selection);
      expect(controller.activeTool, MiDrawTool.selection);
    });

    test('blocks undo, redo, and editing capabilities while allowing remote '
        'sync updates', () {
      final emitted = <MiDrawChange>[];
      final controller = MiDrawController(onChange: emitted.add);
      addTearDown(controller.dispose);

      controller
        ..addElement(_rect(id: 'r1'))
        ..addElement(_rect(id: 'r2', x: 160, index: 'a1'))
        ..addElement(_rect(id: 'r3', x: 300, index: 'a2'))
        ..selectElements(const <String>['r1', 'r2', 'r3'])
        ..setViewMode(enabled: true);
      emitted.clear();

      expect(controller.canUndo, isFalse);
      expect(controller.canRedo, isFalse);
      expect(controller.undo(), isFalse);
      expect(controller.redo(), isFalse);
      expect(controller.canGroupSelection, isFalse);
      expect(controller.canUngroupSelection, isFalse);
      expect(controller.canAlignSelection, isFalse);
      expect(controller.canDistributeSelection, isFalse);

      // Live remote updates MUST still apply in view-only mode without echoing.
      final remote = _rect(
        id: 'remote-1',
        x: 500,
        version: 2,
        versionNonce: 77,
        index: 'a3',
      );
      final change = MiDrawChange(
        source: MiDrawChangeSource.local,
        timestamp: 2000,
        isCommitted: true,
        deltas: <MiDrawElementDelta>[
          MiDrawElementDelta.fromElement(MiDrawElementDeltaOp.added, remote),
        ],
      );
      expect(controller.applyRemoteChange(change), isTrue);
      expect(controller.getElementById('remote-1')?.x, 500);
      expect(emitted, isEmpty);
    });

    testWidgets('MiDrawCanvas syncs viewMode toggle, allows zoom, and blocks '
        'editing shortcuts', (tester) async {
      final controller = MiDrawController()..addElement(_rect(id: 'r1'));
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MiDrawCanvas(
              controller: controller,
              config: const MiDrawConfig(
                viewMode: true,
                showZoomControls: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(controller.viewModeEnabled, isTrue);

      // Focus the canvas and try editing shortcuts.
      final canvasFinder = find.byType(MiDrawCanvas);
      await tester.tap(canvasFinder);
      await tester.pump();

      // Drawing tool shortcut 'R' is blocked.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pump();
      expect(controller.activeTool, isNot(MiDrawTool.rectangle));

      // Delete & select-all shortcuts do not delete or select elements.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      expect(controller.getElementById('r1'), isNotNull);

      // Zoom control still works in view mode.
      final zoomBefore = controller.viewport.zoom;
      controller.viewportController.zoomIn();
      await tester.pump();
      expect(controller.viewport.zoom, greaterThan(zoomBefore));

      // Switching config viewMode back to false re-enables editing.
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
      expect(controller.viewModeEnabled, isFalse);
      controller.setTool(MiDrawTool.rectangle);
      expect(controller.activeTool, MiDrawTool.rectangle);
    });
  });
}
