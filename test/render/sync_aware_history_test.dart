import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

/// Wires two [MiDrawController] instances together in-memory via `onChange` ->
/// `applyRemoteChange` so every committed/history delta propagates to the peer.
(MiDrawController, MiDrawController) _createSyncedPair({
  int seedA = 101,
  int seedB = 202,
}) {
  late MiDrawController clientA;
  late MiDrawController clientB;
  var clockA = 1000;
  var clockB = 2000;

  clientA = MiDrawController(
    random: math.Random(seedA),
    clock: () => clockA += 10,
    onChange: (change) => clientB.applyRemoteChange(change),
  );
  clientB = MiDrawController(
    random: math.Random(seedB),
    clock: () => clockB += 10,
    onChange: (change) => clientA.applyRemoteChange(change),
  );
  addTearDown(clientA.dispose);
  addTearDown(clientB.dispose);
  return (clientA, clientB);
}

ExcalidrawRectangleElement _rect({
  required String id,
  double x = 0,
  double y = 0,
  String backgroundColor = 'transparent',
  String strokeColor = '#1e1e1e',
  String index = 'a0',
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: 100,
  height: 60,
  backgroundColor: backgroundColor,
  strokeColor: strokeColor,
  seed: 42,
  index: index,
  updated: 1000,
);

void main() {
  group('Sync-aware history: two-client scenarios (T4.06)', () {
    test('client undo only reverts its own added element and leaves peer '
        'elements untouched', () {
      final (clientA, clientB) = _createSyncedPair();

      clientA.addElement(_rect(id: 'from-a'));
      expect(clientA.undoStackLength, 1);
      expect(clientB.undoStackLength, 0);
      expect(clientB.getElementById('from-a'), isNotNull);

      clientB.addElement(_rect(id: 'from-b', x: 150, index: 'a1'));
      expect(clientA.undoStackLength, 1);
      expect(clientB.undoStackLength, 1);
      expect(clientA.getElementById('from-b'), isNotNull);

      // Client A undoes its own add; Client B's element stays on both clients.
      expect(clientA.undo(), isTrue);
      expect(clientA.getElementById('from-a'), isNull);
      expect(clientA.getElementById('from-b'), isNotNull);
      expect(clientB.getElementById('from-a'), isNull);
      expect(clientB.getElementById('from-b'), isNotNull);

      // Client A has nothing left to undo; Client B can still undo its own.
      expect(clientA.undo(), isFalse);
      expect(clientB.undo(), isTrue);
      expect(clientA.getElementById('from-b'), isNull);
      expect(clientB.getElementById('from-b'), isNull);
    });

    test('disjoint property edits survive peer undo and redo and converge', () {
      final (clientA, clientB) = _createSyncedPair();

      clientA
        ..addElement(_rect(id: 'shared'))
        ..selectElement('shared')
        ..setBackgroundColor('#ff0000');

      clientB
        ..selectElement('shared')
        ..setStrokeColor('#00ff00');

      expect(clientA.getElementById('shared')?.backgroundColor, '#ff0000');
      expect(clientA.getElementById('shared')?.strokeColor, '#00ff00');
      expect(clientB.getElementById('shared')?.backgroundColor, '#ff0000');
      expect(clientB.getElementById('shared')?.strokeColor, '#00ff00');

      // Client A undoes backgroundColor; B's strokeColor must remain intact.
      expect(clientA.undo(), isTrue);
      for (final client in <MiDrawController>[clientA, clientB]) {
        final el = client.getElementById('shared')!;
        expect(el.backgroundColor, 'transparent');
        expect(el.strokeColor, '#00ff00');
      }

      // Client A redoes backgroundColor; B's strokeColor must remain intact.
      expect(clientA.redo(), isTrue);
      for (final client in <MiDrawController>[clientA, clientB]) {
        final el = client.getElementById('shared')!;
        expect(el.backgroundColor, '#ff0000');
        expect(el.strokeColor, '#00ff00');
      }
    });

    test('same-property concurrent edits use applyLatestChanges semantics on '
        'undo/redo', () {
      final (clientA, clientB) = _createSyncedPair();

      clientA
        ..addElement(_rect(id: 'shared'))
        ..selectElement('shared')
        ..setBackgroundColor('#ff0000')
        ..setBackgroundColor('#0000ff');

      // Peer B overwrites backgroundColor with #ffff00.
      clientB
        ..selectElement('shared')
        ..setBackgroundColor('#ffff00');
      expect(clientA.getElementById('shared')?.backgroundColor, '#ffff00');

      // A undoes -> #ff0000 (while redo captures latest remote #ffff00).
      expect(clientA.undo(), isTrue);
      expect(clientA.getElementById('shared')?.backgroundColor, '#ff0000');
      expect(clientB.getElementById('shared')?.backgroundColor, '#ff0000');

      // Peer B overwrites backgroundColor with #ee82ee.
      clientB.setBackgroundColor('#ee82ee');
      expect(clientA.getElementById('shared')?.backgroundColor, '#ee82ee');

      // A redoes -> #ffff00 (latest remote captured during undo).
      expect(clientA.redo(), isTrue);
      expect(clientA.getElementById('shared')?.backgroundColor, '#ffff00');
      expect(clientB.getElementById('shared')?.backgroundColor, '#ffff00');

      // A undoes -> #ee82ee (latest remote captured during redo).
      expect(clientA.undo(), isTrue);
      expect(clientA.getElementById('shared')?.backgroundColor, '#ee82ee');
      expect(clientB.getElementById('shared')?.backgroundColor, '#ee82ee');

      // A undoes -> transparent (original local base).
      expect(clientA.undo(), isTrue);
      expect(clientA.getElementById('shared')?.backgroundColor, 'transparent');
      expect(clientB.getElementById('shared')?.backgroundColor, 'transparent');
    });

    test('remote soft-delete never corrupts local undo stack of other '
        'elements', () {
      final (clientA, clientB) = _createSyncedPair();

      clientA
        ..addElement(_rect(id: 'a1'))
        ..addElement(_rect(id: 'a2', x: 120, index: 'a1'));

      // Client B deletes a2 remotely.
      clientB
        ..selectElement('a2')
        ..deleteSelectedElements();

      expect(clientA.getElementById('a2'), isNull);
      expect(clientA.getElementById('a1'), isNotNull);

      // Client A moves a1 and undoes it; a2 stays deleted.
      clientA.moveElements(const <String>['a1'], dx: 50, dy: 0);
      expect(clientA.undo(), isTrue);
      expect(clientA.getElementById('a1')?.x, 0);
      expect(clientA.getElementById('a2'), isNull);
      expect(clientB.getElementById('a1')?.x, 0);
      expect(clientB.getElementById('a2'), isNull);
    });
  });
}
