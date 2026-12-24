import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

ExcalidrawRectangleElement _rect({
  required String id,
  double x = 0,
  double y = 0,
  int version = 1,
  int versionNonce = 10,
  bool isDeleted = false,
  String index = 'a0',
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: 80,
  height: 50,
  version: version,
  versionNonce: versionNonce,
  isDeleted: isDeleted,
  index: index,
  updated: 1700000000000,
);

void main() {
  group('MiDrawController.applyRemoteChanges (T4.05)', () {
    test(
      'applies remote deltas and files without polluting undo stack or echoing '
      'onChange',
      () {
        final emitted = <MiDrawChange>[];
        final controller = MiDrawController(
          random: math.Random(5),
          onChange: emitted.add,
        );
        addTearDown(controller.dispose);

        controller.addElement(_rect(id: 'local-1'));
        final undoBefore = controller.undoStackLength;
        emitted.clear();

        final remoteRect = _rect(
          id: 'remote-1',
          x: 200,
          version: 2,
          versionNonce: 99,
          index: 'a1',
        );
        final remoteFile = BinaryFileData(
          id: 'img-1',
          mimeType: 'image/png',
          dataURL: 'data:image/png;base64,BBBB',
          created: 1700000001000,
        );
        final change = MiDrawChange(
          source: MiDrawChangeSource.local,
          timestamp: 1700000001000,
          isCommitted: true,
          deltas: <MiDrawElementDelta>[
            MiDrawElementDelta.fromElement(
              MiDrawElementDeltaOp.added,
              remoteRect,
            ),
          ],
          files: <String, BinaryFileData>{'img-1': remoteFile},
        );

        expect(controller.applyRemoteChange(change), isTrue);
        expect(controller.getElementById('remote-1')?.x, 200);
        expect(controller.scene.files.entries['img-1'], remoteFile);
        expect(controller.undoStackLength, undoBefore);
        expect(emitted, isEmpty);

        // Re-applying identical change is a no-op.
        expect(controller.applyRemoteChange(change), isFalse);
      },
    );

    test('protects inline text editing element from remote overwrite', () {
      final controller = MiDrawController(random: math.Random(9));
      addTearDown(controller.dispose);

      final textEl = ExcalidrawTextElement(
        id: 't1',
        x: 10,
        y: 20,
        width: 100,
        height: 25,
        text: 'local draft',
        originalText: 'local draft',
        versionNonce: 50,
        index: 'a0',
      );
      controller
        ..addElement(textEl)
        ..setEditingElement('t1');

      final remoteText = ExcalidrawTextElement(
        id: 't1',
        x: 10,
        y: 20,
        width: 120,
        height: 25,
        text: 'remote overwrite',
        originalText: 'remote overwrite',
        version: 10,
        versionNonce: 1,
        index: 'a0',
      );
      controller.applyRemoteElements(<ExcalidrawElement>[remoteText]);

      final current = controller.getElementById('t1')! as ExcalidrawTextElement;
      expect(current.text, 'local draft');

      // Once editing ends, remote update with higher version applies cleanly.
      controller.setEditingElement(null);
      expect(
        controller.applyRemoteElements(<ExcalidrawElement>[remoteText]),
        isTrue,
      );
      expect(
        (controller.getElementById('t1')! as ExcalidrawTextElement).text,
        'remote overwrite',
      );
    });

    test('protects elements registered via beginLocalEdit until released', () {
      final controller = MiDrawController(random: math.Random(12));
      addTearDown(controller.dispose);

      controller
        ..addElement(_rect(id: 'r1', x: 5, versionNonce: 50))
        ..beginLocalEdit(const <String>['r1']);

      final remote = _rect(id: 'r1', x: 500, version: 8, versionNonce: 1);
      expect(
        controller.applyRemoteElements(<ExcalidrawElement>[remote]),
        isFalse,
      );
      expect(controller.getElementById('r1')?.x, 5);

      controller.endLocalEdit(const <String>['r1']);
      expect(
        controller.applyRemoteElements(<ExcalidrawElement>[remote]),
        isTrue,
      );
      expect(controller.getElementById('r1')?.x, 500);
    });

    test(
      'protects uncommitted local drag ticks while accepting unrelated remote '
      'updates',
      () {
        final controller = MiDrawController(random: math.Random(15));
        addTearDown(controller.dispose);

        controller
          ..addElement(_rect(id: 'dragged'))
          ..moveElements(
            const <String>['dragged'],
            dx: 40,
            dy: 0,
            captureUpdate: CaptureUpdateAction.eventually,
          );

        final conflictingRemote = _rect(
          id: 'dragged',
          x: 999,
          version: 99,
          versionNonce: 1,
        );
        final unrelatedRemote = _rect(
          id: 'other',
          x: 300,
          version: 2,
          versionNonce: 20,
          index: 'a1',
        );

        expect(
          controller.applyRemoteElements(<ExcalidrawElement>[
            conflictingRemote,
            unrelatedRemote,
          ]),
          isTrue,
        );
        expect(controller.getElementById('dragged')?.x, 40);
        expect(controller.getElementById('other')?.x, 300);

        // Commit the drag and undo: only local drag reverts; remote stays.
        controller.commitHistory();
        expect(controller.undo(), isTrue);
        expect(controller.getElementById('dragged')?.x, 0);
        expect(controller.getElementById('other')?.x, 300);
      },
    );

    test('prunes selection when a non-active element is remotely deleted', () {
      final controller = MiDrawController(random: math.Random(21));
      addTearDown(controller.dispose);

      controller
        ..addElement(_rect(id: 'r1'))
        ..selectElement('r1');
      expect(controller.selectedElementIds, contains('r1'));

      final remoteDelete = _rect(
        id: 'r1',
        version: 3,
        versionNonce: 1,
        isDeleted: true,
      );
      expect(
        controller.applyRemoteElements(<ExcalidrawElement>[remoteDelete]),
        isTrue,
      );
      expect(controller.selectedElementIds, isEmpty);
      expect(
        controller.scene.elements.firstWhere((e) => e.id == 'r1').isDeleted,
        isTrue,
      );
    });
  });
}
