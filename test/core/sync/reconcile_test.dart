import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

ExcalidrawRectangleElement _rect({
  required String id,
  double x = 0,
  int version = 1,
  int versionNonce = 100,
  bool isDeleted = false,
  String? index = 'a0',
  int updated = 1000,
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: 0,
  width: 80,
  height: 50,
  version: version,
  versionNonce: versionNonce,
  isDeleted: isDeleted,
  index: index,
  updated: updated,
);

void main() {
  group('shouldDiscardRemoteElement (T4.03)', () {
    test('higher version wins regardless of versionNonce or updated clock', () {
      final localNewer = _rect(id: 'r1', version: 4, versionNonce: 9999);
      final remoteOlder = _rect(
        id: 'r1',
        version: 3,
        versionNonce: 1,
        updated: 999999,
      );
      expect(shouldDiscardRemoteElement(localNewer, remoteOlder), isTrue);
      expect(shouldDiscardRemoteElement(remoteOlder, localNewer), isFalse);
    });

    test('equal version tie-breaks by lower versionNonce', () {
      final localLowerNonce = _rect(id: 'r1', version: 2, versionNonce: 10);
      final remoteHigherNonce = _rect(id: 'r1', version: 2, versionNonce: 20);

      expect(
        shouldDiscardRemoteElement(localLowerNonce, remoteHigherNonce),
        isTrue,
      );
      expect(
        shouldDiscardRemoteElement(remoteHigherNonce, localLowerNonce),
        isFalse,
      );
    });

    test('identical version and versionNonce keeps local idempotently', () {
      final local = _rect(id: 'r1', version: 2, versionNonce: 42);
      final remote = _rect(id: 'r1', x: 99, version: 2, versionNonce: 42);
      expect(shouldDiscardRemoteElement(local, remote), isTrue);
    });

    test('equal version and versionNonce resolves divergent fractional indices '
        'deterministically', () {
      final localRepaired = _rect(
        id: 'r1',
        version: 2,
        versionNonce: 42,
        index: 'a1G',
      );
      final remoteRepaired = _rect(
        id: 'r1',
        version: 2,
        versionNonce: 42,
        index: 'a18',
      );
      final remoteInvalid = _rect(
        id: 'r1',
        version: 2,
        versionNonce: 42,
        index: 'a00',
      );

      // Smaller valid index wins regardless of arrival order.
      expect(
        shouldDiscardRemoteElement(localRepaired, remoteRepaired),
        isFalse,
      );
      expect(shouldDiscardRemoteElement(remoteRepaired, localRepaired), isTrue);
      // Valid index wins over invalid/missing index.
      expect(shouldDiscardRemoteElement(localRepaired, remoteInvalid), isTrue);
      expect(shouldDiscardRemoteElement(remoteInvalid, localRepaired), isFalse);
    });

    test('activeLocalElementIds protects local element from higher remote', () {
      final local = _rect(id: 'editing', versionNonce: 50);
      final remote = _rect(id: 'editing', version: 10, versionNonce: 1);

      expect(
        shouldDiscardRemoteElement(
          local,
          remote,
          activeLocalElementIds: const <String>{'editing'},
        ),
        isTrue,
      );
    });
  });

  group('reconcileElements & reconcileDeltas (T4.03)', () {
    test('merges disjoint, conflicting, and tombstone elements cleanly', () {
      final local = <ExcalidrawElement>[
        _rect(id: 'local-only', x: 1, versionNonce: 1),
        _rect(id: 'local-wins', x: 10, version: 5, versionNonce: 99),
        _rect(id: 'remote-wins', x: 20, version: 2, versionNonce: 50),
        _rect(id: 'tie-local-wins', x: 30, version: 3, versionNonce: 11),
        _rect(id: 'tie-remote-wins', x: 40, version: 3, versionNonce: 88),
        _rect(id: 'deleted-by-remote', x: 50, version: 2, versionNonce: 5),
      ];
      final remote = <ExcalidrawElement>[
        _rect(id: 'local-wins', x: 100, version: 4, versionNonce: 1),
        _rect(id: 'remote-wins', x: 200, version: 3, versionNonce: 999),
        _rect(id: 'tie-local-wins', x: 300, version: 3, versionNonce: 22),
        _rect(id: 'tie-remote-wins', x: 400, version: 3, versionNonce: 7),
        _rect(
          id: 'deleted-by-remote',
          x: 50,
          version: 3,
          versionNonce: 1,
          isDeleted: true,
        ),
        _rect(id: 'remote-only', x: 600, versionNonce: 6),
        _rect(
          id: 'remote-tombstone',
          x: 700,
          version: 2,
          versionNonce: 7,
          isDeleted: true,
        ),
      ];

      final merged = reconcileElements(local, remote);
      final byId = <String, ExcalidrawElement>{
        for (final el in merged) el.id: el,
      };

      expect(byId['local-only']?.x, 1);
      expect(byId['local-wins']?.x, 10);
      expect(byId['remote-wins']?.x, 200);
      expect(byId['tie-local-wins']?.x, 30);
      expect(byId['tie-remote-wins']?.x, 400);
      expect(byId['deleted-by-remote']?.isDeleted, isTrue);
      expect(byId['remote-only']?.x, 600);
      expect(byId['remote-tombstone']?.isDeleted, isTrue);
    });

    test('resolves duplicate remote entries to the winning version', () {
      final local = <ExcalidrawElement>[_rect(id: 'dup', versionNonce: 50)];
      final remote = <ExcalidrawElement>[
        _rect(id: 'dup', x: 100, version: 4, versionNonce: 10),
        _rect(id: 'dup', x: 50, version: 2, versionNonce: 1),
        _rect(id: 'dup', x: 200, version: 4, versionNonce: 5),
      ];

      final merged = reconcileElements(local, remote);
      expect(merged, hasLength(1));
      expect(merged.single.version, 4);
      expect(merged.single.versionNonce, 5);
      expect(merged.single.x, 200);
    });

    test('is commutative for conflicting edits across two peers', () {
      final peerA = _rect(id: 'shared', x: 10, version: 2, versionNonce: 123);
      final peerB = _rect(id: 'shared', x: 20, version: 2, versionNonce: 45);

      final aThenB = reconcileElements(
        <ExcalidrawElement>[peerA],
        <ExcalidrawElement>[peerB],
      );
      final bThenA = reconcileElements(
        <ExcalidrawElement>[peerB],
        <ExcalidrawElement>[peerA],
      );

      expect(aThenB.single.x, bThenA.single.x);
      expect(aThenB.single.versionNonce, bThenA.single.versionNonce);
      expect(aThenB.single.x, 20);
    });

    test('reconcileDeltas preserves opaque elements verbatim', () {
      final opaque = ExcalidrawElement.fromJson(<String, Object?>{
        'id': 'op-1',
        'type': 'future_type',
        'x': 12,
        'y': 24,
        'width': 100,
        'height': 50,
        'version': 3,
        'versionNonce': 77,
        'isDeleted': false,
        'index': 'a1',
        'extra': 'keep-me',
      });
      final delta = MiDrawElementDelta.fromElement(
        MiDrawElementDeltaOp.added,
        opaque,
      );

      final merged = reconcileDeltas(const <ExcalidrawElement>[], [delta]);
      expect(merged, hasLength(1));
      expect(merged.single.toJson()['type'], 'future_type');
      expect(merged.single.toJson()['extra'], 'keep-me');
    });
  });

  group('orderAndRepairFractionalIndices (T4.04)', () {
    test('converges identically when peers receive colliding indices in '
        'different orders', () {
      final a = _rect(id: 'el-a', index: 'a1', version: 2, versionNonce: 10);
      final b = _rect(id: 'el-b', index: 'a1', version: 2, versionNonce: 20);
      final c = _rect(id: 'el-c', index: 'a1', version: 2, versionNonce: 30);
      final anchorLow = _rect(id: 'low');
      final anchorHigh = _rect(id: 'high', index: 'a2');

      final peer1 = reconcileElements(
        <ExcalidrawElement>[anchorLow, c, a, anchorHigh],
        <ExcalidrawElement>[b],
      );
      final peer2 = reconcileElements(
        <ExcalidrawElement>[anchorHigh, b, anchorLow],
        <ExcalidrawElement>[c, a],
      );

      expect(
        peer1.map((e) => e.id).toList(),
        equals(const <String>['low', 'el-a', 'el-b', 'el-c', 'high']),
      );
      expect(
        peer1.map((e) => e.id).toList(),
        equals(peer2.map((e) => e.id).toList()),
      );
      expect(
        peer1.map((e) => e.index).toList(),
        equals(peer2.map((e) => e.index).toList()),
      );

      // Non-conflicting neighbor keys stay untouched and all keys are valid
      // and strictly increasing.
      expect(peer1.first.index, 'a0');
      expect(peer1.last.index, 'a2');
      for (var i = 0; i < peer1.length; i++) {
        expect(isValidFractionalIndex(peer1[i].index), isTrue);
        if (i > 0) {
          expect(peer1[i - 1].index!.compareTo(peer1[i].index!), lessThan(0));
        }
      }

      // Repairing indices must not bump version/versionNonce.
      final repairedB = peer1.firstWhere((e) => e.id == 'el-b');
      expect(repairedB.version, 2);
      expect(repairedB.versionNonce, 20);
    });

    test('places missing and invalid indices deterministically and repairs '
        'them', () {
      final valid = _rect(id: 'valid');
      final missingB = _rect(id: 'm-b', index: null);
      final missingA = _rect(id: 'm-a', index: null);
      final malformed = _rect(id: 'bad', index: 'a00'); // trailing zero invalid

      final peer1 = reconcileElements(<ExcalidrawElement>[
        missingB,
        valid,
        malformed,
        missingA,
      ], const <ExcalidrawElement>[]);
      final peer2 = reconcileElements(<ExcalidrawElement>[
        malformed,
        missingA,
        missingB,
        valid,
      ], const <ExcalidrawElement>[]);

      expect(
        peer1.map((e) => e.id).toList(),
        equals(const <String>['valid', 'bad', 'm-a', 'm-b']),
      );
      expect(
        peer1.map((e) => e.index).toList(),
        equals(peer2.map((e) => e.index).toList()),
      );
      expect(peer1.first.index, 'a0');
      for (var i = 0; i < peer1.length; i++) {
        expect(isValidFractionalIndex(peer1[i].index), isTrue);
        if (i > 0) {
          expect(peer1[i - 1].index!.compareTo(peer1[i].index!), lessThan(0));
        }
      }
    });

    test('leaves already valid strictly ordered elements untouched', () {
      final el1 = _rect(id: 'x1');
      final el2 = _rect(id: 'x2', index: 'a1');
      final el3 = _rect(id: 'x3', index: 'a2');

      final repaired = orderAndRepairFractionalIndices(<ExcalidrawElement>[
        el3,
        el1,
        el2,
      ]);
      expect(repaired.map((e) => e.id).toList(), <String>['x1', 'x2', 'x3']);
      expect(repaired.map((e) => e.index).toList(), <String>['a0', 'a1', 'a2']);
    });

    test('handles deleted tombstones colliding on the same index', () {
      final active = _rect(id: 'z-active', index: 'a1');
      final deleted = _rect(id: 'a-deleted', index: 'a1', isDeleted: true);

      final result = orderAndRepairFractionalIndices(<ExcalidrawElement>[
        active,
        deleted,
      ]);
      expect(result.map((e) => e.id).toList(), <String>[
        'a-deleted',
        'z-active',
      ]);
      expect(result[0].index!.compareTo(result[1].index!), lessThan(0));
      expect(result[0].isDeleted, isTrue);
      expect(result[1].isDeleted, isFalse);
    });
  });
}
