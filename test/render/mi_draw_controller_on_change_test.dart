import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

ExcalidrawRectangleElement _rect({
  required String id,
  double x = 0,
  double y = 0,
  int version = 1,
  int versionNonce = 10,
  String index = 'a0',
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: 80,
  height: 50,
  version: version,
  versionNonce: versionNonce,
  index: index,
  updated: 1700000000000,
);

void main() {
  group('MiDrawController onChange sync deltas (T4.02)', () {
    test(
      'emits versioned added/updated/removed deltas with optional snapshot',
      () {
        final changes = <MiDrawChange>[];
        var now = 1000;
        final controller = MiDrawController(
          random: math.Random(7),
          clock: () => now,
          onChange: changes.add,
          includeSnapshotInChanges: true,
        );
        addTearDown(controller.dispose);

        final rect = _rect(id: 'r1');
        controller.addElement(rect);

        expect(changes, hasLength(1));
        expect(changes.last.source, MiDrawChangeSource.local);
        expect(changes.last.isCommitted, isTrue);
        expect(changes.last.deltas.single.op, MiDrawElementDeltaOp.added);
        expect(changes.last.deltas.single.id, 'r1');
        expect(changes.last.deltas.single.version, 1);
        expect(changes.last.deltas.single.isDeleted, isFalse);
        expect(changes.last.deltas.single.index, 'a0');
        expect(changes.last.snapshotElements, hasLength(1));

        now = 1100;
        controller.moveElements(const <String>['r1'], dx: 30, dy: 20);
        expect(changes, hasLength(2));
        expect(changes.last.deltas.single.op, MiDrawElementDeltaOp.updated);
        expect(changes.last.deltas.single.version, greaterThan(1));

        now = 1200;
        controller
          ..selectElement('r1')
          ..deleteSelectedElements();
        expect(changes, hasLength(3));
        expect(changes.last.deltas.single.op, MiDrawElementDeltaOp.removed);
        expect(changes.last.deltas.single.isDeleted, isTrue);
      },
    );

    test(
      'throttles high-frequency uncommitted moves and flushes on commit',
      () {
        final changes = <MiDrawChange>[];
        var now = 2000;
        final controller = MiDrawController(
          random: math.Random(11),
          clock: () => now,
          onChange: changes.add,
          onChangeThrottle: const Duration(milliseconds: 200),
        );
        addTearDown(controller.dispose);

        controller.addElement(_rect(id: 'r1'));
        changes.clear();

        // Simulate 5 drag ticks within 40 ms (well inside the 200 ms window).
        for (var i = 0; i < 5; i++) {
          now += 10;
          controller.moveElements(
            const <String>['r1'],
            dx: 5,
            dy: 0,
            captureUpdate: CaptureUpdateAction.eventually,
          );
        }
        // At most 1 leading emission fired during the 5 ticks.
        expect(changes.length, lessThanOrEqualTo(1));

        now += 10;
        controller.commitHistory();
        expect(changes.last.isCommitted, isTrue);
        expect(changes.last.deltas.single.element.x, 25);
      },
    );

    test('emits history source on undo/redo and suppresses never actions', () {
      final changes = <MiDrawChange>[];
      var now = 3000;
      final controller = MiDrawController(
        random: math.Random(19),
        clock: () => now,
        onChange: changes.add,
      );
      addTearDown(controller.dispose);

      controller.addElement(_rect(id: 'r1'));
      changes.clear();

      controller.moveElements(
        const <String>['r1'],
        dx: 10,
        dy: 0,
        captureUpdate: CaptureUpdateAction.never,
      );
      expect(changes, isEmpty);

      now = 3100;
      controller.moveElements(const <String>['r1'], dx: 15, dy: 0);
      expect(changes, hasLength(1));
      final movedVersion = changes.last.deltas.single.version;

      now = 3200;
      expect(controller.undo(), isTrue);
      expect(changes, hasLength(2));
      expect(changes.last.source, MiDrawChangeSource.history);
      expect(changes.last.isCommitted, isTrue);
      expect(changes.last.deltas.single.version, greaterThan(movedVersion));

      now = 3300;
      expect(controller.redo(), isTrue);
      expect(changes, hasLength(3));
      expect(changes.last.source, MiDrawChangeSource.history);
      expect(changes.last.isCommitted, isTrue);
    });

    test('loadScene resets baseline without emitting deltas', () {
      final changes = <MiDrawChange>[];
      final controller = MiDrawController(onChange: changes.add);
      addTearDown(controller.dispose);

      controller.loadScene(
        Scene(elements: <ExcalidrawElement>[_rect(id: 'a')]),
      );
      expect(changes, isEmpty);

      controller.addElement(_rect(id: 'b', index: 'a1'));
      expect(changes, hasLength(1));
      expect(changes.single.deltas.single.id, 'b');
    });
  });

  group('MiDrawCanvas onChange forwarding', () {
    testWidgets('forwards controller deltas to widget callback', (
      tester,
    ) async {
      final controller = MiDrawController(random: math.Random(3));
      addTearDown(controller.dispose);
      final received = <MiDrawChange>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MiDrawCanvas(controller: controller, onChange: received.add),
          ),
        ),
      );

      controller.addElement(_rect(id: 'w1'));
      await tester.pump();

      expect(received, hasLength(1));
      expect(received.single.deltas.single.id, 'w1');
      expect(received.single.deltas.single.op, MiDrawElementDeltaOp.added);
    });
  });
}
