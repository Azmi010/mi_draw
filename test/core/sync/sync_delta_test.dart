import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

ExcalidrawRectangleElement _rect({
  String id = 'r1',
  double x = 0,
  double y = 0,
  int version = 1,
  int versionNonce = 100,
  bool isDeleted = false,
  String? index = 'a0',
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: 100,
  height: 60,
  seed: 42,
  version: version,
  versionNonce: versionNonce,
  isDeleted: isDeleted,
  index: index,
  updated: 1700000000000,
);

void main() {
  group('MiDrawElementDelta & MiDrawChange JSON', () {
    test('round-trips added, updated, and removed deltas with snapshot', () {
      final added = _rect(versionNonce: 11);
      final updated = _rect(
        id: 'r2',
        x: 50,
        version: 3,
        versionNonce: 33,
        index: 'a1',
      );
      final removed = _rect(
        id: 'r3',
        version: 5,
        versionNonce: 55,
        isDeleted: true,
        index: 'a2',
      );
      final file = BinaryFileData(
        id: 'f1',
        mimeType: 'image/png',
        dataURL: 'data:image/png;base64,AAAA',
        created: 1700000000000,
      );

      final change = MiDrawChange(
        source: MiDrawChangeSource.local,
        timestamp: 1700000001234,
        isCommitted: true,
        deltas: <MiDrawElementDelta>[
          MiDrawElementDelta.fromElement(MiDrawElementDeltaOp.added, added),
          MiDrawElementDelta.fromElement(MiDrawElementDeltaOp.updated, updated),
          MiDrawElementDelta.fromElement(MiDrawElementDeltaOp.removed, removed),
        ],
        snapshotElements: <ExcalidrawElement>[added, updated, removed],
        files: <String, BinaryFileData>{'f1': file},
      );

      final encoded = change.toJson();
      expect(encoded['type'], 'mi_draw/delta');
      expect(encoded['schemaVersion'], 1);

      final decoded = MiDrawChange.fromJson(encoded);
      expect(decoded.type, MiDrawChange.formatType);
      expect(decoded.schemaVersion, MiDrawChange.currentSchemaVersion);
      expect(decoded.source, MiDrawChangeSource.local);
      expect(decoded.timestamp, 1700000001234);
      expect(decoded.isCommitted, isTrue);
      expect(decoded.deltas, hasLength(3));
      expect(decoded.deltas[0].op, MiDrawElementDeltaOp.added);
      expect(decoded.deltas[1].op, MiDrawElementDeltaOp.updated);
      expect(decoded.deltas[2].op, MiDrawElementDeltaOp.removed);
      expect(decoded.deltas[2].isDeleted, isTrue);
      expect(decoded.snapshotElements, hasLength(3));
      expect(decoded.files?['f1']?.dataURL, 'data:image/png;base64,AAAA');
    });

    test('preserves opaque unknown element types verbatim', () {
      final opaque = ExcalidrawElement.fromJson(<String, Object?>{
        'id': 'op-1',
        'type': 'future_widget',
        'x': 10,
        'y': 20,
        'width': 200,
        'height': 100,
        'version': 2,
        'versionNonce': 777,
        'isDeleted': false,
        'index': 'a5',
        'customPayload': <String, Object?>{'hello': 'world'},
      });

      final delta = MiDrawElementDelta.fromElement(
        MiDrawElementDeltaOp.added,
        opaque,
      );
      final roundTrip = MiDrawElementDelta.fromJson(delta.toJson());
      expect(roundTrip.element.type, ExcalidrawElementType.unknown);
      expect(roundTrip.element.toJson()['type'], 'future_widget');
      expect(roundTrip.element.toJson()['customPayload'], <String, Object?>{
        'hello': 'world',
      });
    });

    test('rejects mismatched header metadata', () {
      final el = _rect(version: 2, versionNonce: 200);
      final base = MiDrawElementDelta.fromElement(
        MiDrawElementDeltaOp.updated,
        el,
      ).toJson();

      expect(
        () => MiDrawElementDelta.fromJson(<String, Object?>{
          ...base,
          'id': 'other',
        }),
        throwsFormatException,
      );
      expect(
        () => MiDrawElementDelta.fromJson(<String, Object?>{
          ...base,
          'version': 99,
        }),
        throwsFormatException,
      );
      expect(
        () => MiDrawElementDelta.fromJson(<String, Object?>{
          ...base,
          'versionNonce': 999,
        }),
        throwsFormatException,
      );
      expect(
        () => MiDrawElementDelta.fromJson(<String, Object?>{
          ...base,
          'isDeleted': true,
        }),
        throwsFormatException,
      );
      expect(
        () => MiDrawElementDelta.fromJson(<String, Object?>{
          ...base,
          'index': 'z9',
        }),
        throwsFormatException,
      );
    });
  });

  group('computeSyncElementDeltas', () {
    test('classifies added, updated, soft-removed, and vanished elements', () {
      final prev = <String, ExcalidrawElement>{
        'keep': _rect(id: 'keep', versionNonce: 1),
        'edit': _rect(id: 'edit', versionNonce: 2),
        'del': _rect(id: 'del', versionNonce: 3),
        'vanish': _rect(id: 'vanish', version: 2, versionNonce: 4),
      };
      final next = <String, ExcalidrawElement>{
        'keep': _rect(id: 'keep', versionNonce: 1),
        'edit': _rect(id: 'edit', x: 25, version: 2, versionNonce: 20),
        'del': _rect(id: 'del', version: 2, versionNonce: 30, isDeleted: true),
        'add': _rect(id: 'add', versionNonce: 40),
      };

      final deltas = computeSyncElementDeltas(prev, next);
      final byId = <String, MiDrawElementDelta>{
        for (final d in deltas) d.id: d,
      };

      expect(byId.containsKey('keep'), isFalse);
      expect(byId['edit']?.op, MiDrawElementDeltaOp.updated);
      expect(byId['edit']?.version, 2);
      expect(byId['del']?.op, MiDrawElementDeltaOp.removed);
      expect(byId['del']?.isDeleted, isTrue);
      expect(byId['add']?.op, MiDrawElementDeltaOp.added);
      expect(byId['vanish']?.op, MiDrawElementDeltaOp.removed);
      expect(byId['vanish']?.isDeleted, isTrue);
      expect(byId['vanish']?.version, 3);
    });
  });

  group('MiDrawChangeThrottler', () {
    test('coalesces added+updated, added+removed, updated+removed, and '
        'removed+added within a single window', () {
      final emitted = <MiDrawChange>[];
      var now = 1000;
      final throttler =
          MiDrawChangeThrottler(
            onEmit: emitted.add,
            throttle: const Duration(milliseconds: 200),
            clock: () => now,
          )..add(
            deltas: <MiDrawElementDelta>[
              MiDrawElementDelta.fromElement(
                MiDrawElementDeltaOp.added,
                _rect(id: 'prime', versionNonce: 1),
              ),
            ],
            source: MiDrawChangeSource.local,
            isCommitted: false,
          );
      expect(emitted, hasLength(1));

      now = 1050;
      // added + updated -> added (v2)
      throttler
        ..add(
          deltas: <MiDrawElementDelta>[
            MiDrawElementDelta.fromElement(
              MiDrawElementDeltaOp.added,
              _rect(id: 'a', versionNonce: 10),
            ),
          ],
          source: MiDrawChangeSource.local,
          isCommitted: false,
        )
        ..add(
          deltas: <MiDrawElementDelta>[
            MiDrawElementDelta.fromElement(
              MiDrawElementDeltaOp.updated,
              _rect(id: 'a', x: 50, version: 2, versionNonce: 11),
            ),
          ],
          source: MiDrawChangeSource.local,
          isCommitted: false,
        )
        // added + removed -> cancelled
        ..add(
          deltas: <MiDrawElementDelta>[
            MiDrawElementDelta.fromElement(
              MiDrawElementDeltaOp.added,
              _rect(id: 'temp', versionNonce: 20),
            ),
          ],
          source: MiDrawChangeSource.local,
          isCommitted: false,
        )
        ..add(
          deltas: <MiDrawElementDelta>[
            MiDrawElementDelta.fromElement(
              MiDrawElementDeltaOp.removed,
              _rect(id: 'temp', version: 2, versionNonce: 21, isDeleted: true),
            ),
          ],
          source: MiDrawChangeSource.local,
          isCommitted: false,
        )
        // updated + removed -> removed
        ..add(
          deltas: <MiDrawElementDelta>[
            MiDrawElementDelta.fromElement(
              MiDrawElementDeltaOp.updated,
              _rect(id: 'u', version: 2, versionNonce: 30),
            ),
          ],
          source: MiDrawChangeSource.local,
          isCommitted: false,
        )
        ..add(
          deltas: <MiDrawElementDelta>[
            MiDrawElementDelta.fromElement(
              MiDrawElementDeltaOp.removed,
              _rect(id: 'u', version: 3, versionNonce: 31, isDeleted: true),
            ),
          ],
          source: MiDrawChangeSource.local,
          isCommitted: false,
        )
        // removed + added -> updated
        ..add(
          deltas: <MiDrawElementDelta>[
            MiDrawElementDelta.fromElement(
              MiDrawElementDeltaOp.removed,
              _rect(id: 'r', version: 2, versionNonce: 40, isDeleted: true),
            ),
          ],
          source: MiDrawChangeSource.local,
          isCommitted: false,
        )
        ..add(
          deltas: <MiDrawElementDelta>[
            MiDrawElementDelta.fromElement(
              MiDrawElementDeltaOp.added,
              _rect(id: 'r', version: 3, versionNonce: 41),
            ),
          ],
          source: MiDrawChangeSource.local,
          isCommitted: false,
        );

      // Still only the initial emit inside the throttle window.
      expect(emitted, hasLength(1));
      throttler.flush();
      expect(emitted, hasLength(2));

      final byId = <String, MiDrawElementDelta>{
        for (final d in emitted[1].deltas) d.id: d,
      };
      expect(byId.containsKey('temp'), isFalse);
      expect(byId['a']?.op, MiDrawElementDeltaOp.added);
      expect(byId['a']?.version, 2);
      expect(byId['u']?.op, MiDrawElementDeltaOp.removed);
      expect(byId['u']?.version, 3);
      expect(byId['r']?.op, MiDrawElementDeltaOp.updated);
      expect(byId['r']?.version, 3);

      throttler.dispose();
    });

    test('flushes immediately on commit and ignores remote source', () {
      final emitted = <MiDrawChange>[];
      var now = 500;
      final throttler =
          MiDrawChangeThrottler(
            onEmit: emitted.add,
            throttle: const Duration(seconds: 5),
            includeSnapshot: true,
            clock: () => now,
          )..add(
            deltas: <MiDrawElementDelta>[
              MiDrawElementDelta.fromElement(
                MiDrawElementDeltaOp.added,
                _rect(id: 'remote-1'),
              ),
            ],
            source: MiDrawChangeSource.remote,
            isCommitted: true,
          );
      expect(emitted, isEmpty);

      final el1 = _rect(versionNonce: 1);
      final el2 = _rect(x: 10, version: 2, versionNonce: 2);
      throttler.add(
        deltas: <MiDrawElementDelta>[
          MiDrawElementDelta.fromElement(MiDrawElementDeltaOp.added, el1),
        ],
        source: MiDrawChangeSource.local,
        isCommitted: false,
        snapshotElements: <ExcalidrawElement>[el1],
      );
      expect(emitted, hasLength(1));

      now = 510;
      throttler.add(
        deltas: <MiDrawElementDelta>[
          MiDrawElementDelta.fromElement(MiDrawElementDeltaOp.updated, el2),
        ],
        source: MiDrawChangeSource.local,
        isCommitted: true,
        snapshotElements: <ExcalidrawElement>[el2],
      );
      expect(emitted, hasLength(2));
      expect(emitted[1].isCommitted, isTrue);
      expect(emitted[1].deltas.single.version, 2);
      expect(emitted[1].snapshotElements, hasLength(1));

      throttler.dispose();
    });
  });
}
