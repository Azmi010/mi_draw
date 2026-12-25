import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

/// Canonical comparable snapshot of an element for convergence assertions.
///
/// Compares fields that affect document state, conflict resolution, and
/// z-order convergence (`id`, `type`, `x`, `y`, `strokeColor`,
/// `backgroundColor`, `version`, `versionNonce`, `isDeleted`, `index`).
Map<String, Object?> _canonical(ExcalidrawElement element) => <String, Object?>{
  'id': element.id,
  'type': element.type.name,
  'x': element.x,
  'y': element.y,
  'strokeColor': element.strokeColor,
  'backgroundColor': element.backgroundColor,
  'version': element.version,
  'versionNonce': element.versionNonce,
  'isDeleted': element.isDeleted,
  'index': element.index,
};

List<Map<String, Object?>> _canonicalList(List<ExcalidrawElement> elements) =>
    elements.map(_canonical).toList(growable: false);

void _expectStrictlyValidOrderedIndices(List<ExcalidrawElement> elements) {
  for (var i = 0; i < elements.length; i++) {
    final index = elements[i].index;
    expect(
      isValidFractionalIndex(index),
      isTrue,
      reason: 'Element ${elements[i].id} has invalid index "$index"',
    );
    if (i > 0) {
      final prev = elements[i - 1].index!;
      expect(
        prev.compareTo(index!),
        lessThan(0),
        reason:
            'Indices not strictly increasing at $i: '
            '${elements[i - 1].id}("$prev") vs ${elements[i].id}("$index")',
      );
    }
  }
}

ExcalidrawRectangleElement _rect({
  required String id,
  required double x,
  required double y,
  required String strokeColor,
  required String backgroundColor,
  required int version,
  required int versionNonce,
  required bool isDeleted,
  required String? index,
  required int updated,
}) => ExcalidrawRectangleElement(
  id: id,
  x: x,
  y: y,
  width: 80,
  height: 50,
  strokeColor: strokeColor,
  backgroundColor: backgroundColor,
  seed: 42,
  version: version,
  versionNonce: versionNonce,
  isDeleted: isDeleted,
  index: index,
  updated: updated,
);

const List<String> _palette = <String>[
  '#1e1e1e',
  '#e03131',
  '#2f9e44',
  '#1971c2',
  '#f08c00',
  'transparent',
];

const List<String?> _candidateIndices = <String?>[
  'a0',
  'a1',
  'a2',
  'a3',
  'a0V',
  'a1V',
  'a00', // intentionally invalid (trailing zero)
  null, // intentionally missing
];

class _SimClient {
  _SimClient(this.name);

  final String name;
  List<ExcalidrawElement> elements = <ExcalidrawElement>[];
  final List<ExcalidrawElement> outbox = <ExcalidrawElement>[];

  ExcalidrawElement? byId(String id) {
    for (final el in elements) {
      if (el.id == id) {
        return el;
      }
    }
    return null;
  }

  void applyLocal(ExcalidrawElement element) {
    elements = reconcileElements(elements, <ExcalidrawElement>[element]);
    final stored = byId(element.id)!;
    outbox.add(stored);
  }

  void receive(List<ExcalidrawElement> remote) {
    elements = reconcileElements(elements, remote);
  }
}

void _flushNetwork({
  required List<_SimClient> clients,
  required math.Random rng,
  required bool shuffle,
  required bool duplicate,
}) {
  // Collect all pending outbound envelopes paired with their sender index.
  final deliveries = <(int targetIdx, List<ExcalidrawElement> payload)>[];
  for (var sender = 0; sender < clients.length; sender++) {
    final outbox = clients[sender].outbox;
    if (outbox.isEmpty) {
      continue;
    }
    for (final element in outbox) {
      for (var target = 0; target < clients.length; target++) {
        if (target == sender) {
          continue;
        }
        deliveries.add((target, <ExcalidrawElement>[element]));
        if (duplicate && rng.nextDouble() < 0.25) {
          deliveries.add((target, <ExcalidrawElement>[element]));
        }
      }
    }
    outbox.clear();
  }

  if (shuffle) {
    deliveries.shuffle(rng);
  }

  for (final delivery in deliveries) {
    clients[delivery.$1].receive(delivery.$2);
  }
}

void _fullAntiEntropySync(List<_SimClient> clients) {
  for (var round = 0; round < 2; round++) {
    for (var i = 0; i < clients.length; i++) {
      for (var j = 0; j < clients.length; j++) {
        if (i == j) {
          continue;
        }
        clients[j].receive(clients[i].elements);
      }
    }
  }
}

ExcalidrawElement _generateRandomEdit({
  required _SimClient client,
  required List<String> elementIds,
  required math.Random rng,
  required int step,
}) {
  final id = elementIds[rng.nextInt(elementIds.length)];
  final existing = client.byId(id);

  // Occasionally force identical versions to stress versionNonce tie-breaking.
  final forceVersionCollision = existing != null && rng.nextDouble() < 0.2;
  final nextVersion = existing == null
      ? 1 + rng.nextInt(3)
      : (forceVersionCollision
            ? existing.version
            : existing.version + 1 + rng.nextInt(2));
  final nextNonce = rng.nextInt(1 << 20);
  final isDeleted = existing == null
      ? rng.nextDouble() < 0.1
      : (rng.nextDouble() < 0.2 ? !existing.isDeleted : existing.isDeleted);
  final index = _candidateIndices[rng.nextInt(_candidateIndices.length)];

  return _rect(
    id: id,
    x: rng.nextInt(500).toDouble(),
    y: rng.nextInt(500).toDouble(),
    strokeColor: _palette[rng.nextInt(_palette.length - 1)],
    backgroundColor: _palette[rng.nextInt(_palette.length)],
    version: nextVersion,
    versionNonce: nextNonce,
    isDeleted: isDeleted,
    index: index,
    updated: 1000 + step,
  );
}

void main() {
  group('Core reconcile property tests (T4.07)', () {
    test('idempotency: reconciling a state with itself is unchanged', () {
      final rng = math.Random(1001);
      final elementIds = List<String>.generate(12, (i) => 'el-$i');

      for (var trial = 0; trial < 50; trial++) {
        final client = _SimClient('A');
        for (var step = 0; step < 20; step++) {
          client.applyLocal(
            _generateRandomEdit(
              client: client,
              elementIds: elementIds,
              rng: rng,
              step: step,
            ),
          );
        }

        final once = _canonicalList(client.elements);
        final twice = _canonicalList(
          reconcileElements(client.elements, client.elements),
        );

        expect(twice, equals(once), reason: 'trial=$trial');
        _expectStrictlyValidOrderedIndices(client.elements);
      }
    });

    test('commutativity: reconcile(A, B) == reconcile(B, A) across random '
        'states', () {
      final rng = math.Random(2002);
      final elementIds = List<String>.generate(10, (i) => 'item-$i');

      for (var trial = 0; trial < 100; trial++) {
        final a = _SimClient('A');
        final b = _SimClient('B');

        for (var step = 0; step < 15; step++) {
          a.applyLocal(
            _generateRandomEdit(
              client: a,
              elementIds: elementIds,
              rng: rng,
              step: step,
            ),
          );
          b.applyLocal(
            _generateRandomEdit(
              client: b,
              elementIds: elementIds,
              rng: rng,
              step: step + 100,
            ),
          );
        }

        final ab = reconcileElements(a.elements, b.elements);
        final ba = reconcileElements(b.elements, a.elements);

        expect(
          _canonicalList(ab),
          equals(_canonicalList(ba)),
          reason: 'trial=$trial',
        );
        _expectStrictlyValidOrderedIndices(ab);
        _expectStrictlyValidOrderedIndices(ba);
      }
    });

    test('associativity & order-independence for 3 clients with colliding '
        'versions and indices', () {
      final rng = math.Random(3003);
      final elementIds = List<String>.generate(8, (i) => 'shared-$i');

      for (var trial = 0; trial < 100; trial++) {
        final a = _SimClient('A');
        final b = _SimClient('B');
        final c = _SimClient('C');

        for (var step = 0; step < 12; step++) {
          a.applyLocal(
            _generateRandomEdit(
              client: a,
              elementIds: elementIds,
              rng: rng,
              step: step,
            ),
          );
          b.applyLocal(
            _generateRandomEdit(
              client: b,
              elementIds: elementIds,
              rng: rng,
              step: step + 100,
            ),
          );
          c.applyLocal(
            _generateRandomEdit(
              client: c,
              elementIds: elementIds,
              rng: rng,
              step: step + 200,
            ),
          );
        }

        // Associativity holds on the element-wise conflict-resolution CRDT
        // merge (sortAndRepairIndices: false), followed by a single
        // deterministic orderAndRepairFractionalIndices pass.
        final abThenC = orderAndRepairFractionalIndices(
          reconcileElements(
            reconcileElements(
              a.elements,
              b.elements,
              sortAndRepairIndices: false,
            ),
            c.elements,
            sortAndRepairIndices: false,
          ),
        );
        final aThenBC = orderAndRepairFractionalIndices(
          reconcileElements(
            a.elements,
            reconcileElements(
              b.elements,
              c.elements,
              sortAndRepairIndices: false,
            ),
            sortAndRepairIndices: false,
          ),
        );
        final caThenB = orderAndRepairFractionalIndices(
          reconcileElements(
            reconcileElements(
              c.elements,
              a.elements,
              sortAndRepairIndices: false,
            ),
            b.elements,
            sortAndRepairIndices: false,
          ),
        );

        expect(
          _canonicalList(abThenC),
          equals(_canonicalList(aThenBC)),
          reason: 'trial=$trial ((A+B)+C vs A+(B+C))',
        );
        expect(
          _canonicalList(abThenC),
          equals(_canonicalList(caThenB)),
          reason: 'trial=$trial ((A+B)+C vs (C+A)+B)',
        );
        _expectStrictlyValidOrderedIndices(abThenC);
      }
    });
  });

  group('Core reconcile fuzz tests (T4.07)', () {
    test('2-client fuzz with concurrent edits, reordering, duplication, and '
        'partitions converges', () {
      final rng = math.Random(4004);
      final elementIds = List<String>.generate(12, (i) => 'doc-$i');

      for (var trial = 0; trial < 40; trial++) {
        final clients = <_SimClient>[_SimClient('A'), _SimClient('B')];

        for (var round = 0; round < 25; round++) {
          // Concurrent edits on both clients (including possible partitions).
          for (var e = 0; e < 1 + rng.nextInt(3); e++) {
            final actor = clients[rng.nextInt(clients.length)];
            actor.applyLocal(
              _generateRandomEdit(
                client: actor,
                elementIds: elementIds,
                rng: rng,
                step: round * 10 + e,
              ),
            );
          }

          // Simulate intermittent network partition: only flush ~60% of rounds.
          if (rng.nextDouble() < 0.6) {
            _flushNetwork(
              clients: clients,
              rng: rng,
              shuffle: true,
              duplicate: true,
            );
          }
        }

        // Heal partition: flush remaining outboxes and run anti-entropy sync.
        _flushNetwork(
          clients: clients,
          rng: rng,
          shuffle: true,
          duplicate: false,
        );
        _fullAntiEntropySync(clients);

        final canonicalA = _canonicalList(clients[0].elements);
        final canonicalB = _canonicalList(clients[1].elements);
        expect(canonicalB, equals(canonicalA), reason: 'trial=$trial');
        _expectStrictlyValidOrderedIndices(clients[0].elements);
      }
    });

    test('3-client fuzz with concurrent edits, reordering, duplication, and '
        'partitions converges', () {
      final rng = math.Random(5005);
      final elementIds = List<String>.generate(14, (i) => 'tri-$i');

      for (var trial = 0; trial < 40; trial++) {
        final clients = <_SimClient>[
          _SimClient('A'),
          _SimClient('B'),
          _SimClient('C'),
        ];

        for (var round = 0; round < 30; round++) {
          for (var e = 0; e < 1 + rng.nextInt(4); e++) {
            final actor = clients[rng.nextInt(clients.length)];
            actor.applyLocal(
              _generateRandomEdit(
                client: actor,
                elementIds: elementIds,
                rng: rng,
                step: round * 10 + e,
              ),
            );
          }

          if (rng.nextDouble() < 0.55) {
            _flushNetwork(
              clients: clients,
              rng: rng,
              shuffle: true,
              duplicate: true,
            );
          }
        }

        // Heal partition: deliver remaining deltas and sync all pairs.
        _flushNetwork(
          clients: clients,
          rng: rng,
          shuffle: true,
          duplicate: false,
        );
        _fullAntiEntropySync(clients);

        final expected = _canonicalList(clients[0].elements);
        for (var i = 1; i < clients.length; i++) {
          expect(
            _canonicalList(clients[i].elements),
            equals(expected),
            reason: 'trial=$trial client=${clients[i].name}',
          );
          _expectStrictlyValidOrderedIndices(clients[i].elements);
        }
      }
    });
  });
}
