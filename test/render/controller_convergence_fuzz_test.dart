import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

/// Canonical snapshot of a controller's full element list (including tombstones
/// and fractional indices) for convergence assertions.
List<Map<String, Object?>> _snapshot(MiDrawController controller) => controller
    .scene
    .elements
    .map(
      (element) => <String, Object?>{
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
      },
    )
    .toList(growable: false);

void _expectValidOrderedIndices(MiDrawController controller) {
  final elements = controller.scene.elements;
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

class _NetworkPeer {
  _NetworkPeer({
    required this.name,
    required int seed,
    required int initialClock,
    required this.onEmit,
  }) : clock = initialClock {
    controller = MiDrawController(
      random: math.Random(seed),
      clock: () => clock += 10,
      onChange: (change) => onEmit(this, change),
    );
  }

  final String name;
  final void Function(_NetworkPeer sender, MiDrawChange change) onEmit;
  int clock;
  late final MiDrawController controller;
}

class _NetworkEnvelope {
  _NetworkEnvelope({required this.target, required this.change});

  final _NetworkPeer target;
  final MiDrawChange change;
}

/// Runs a randomized multi-client controller simulation with delayed,
/// out-of-order, and duplicated [MiDrawChange] delivery, local edits, undo/redo,
/// soft-deletes, and `beginLocalEdit`/`endLocalEdit` protection.
void _runControllerFuzz({
  required int clientCount,
  required int trials,
  required int stepsPerTrial,
  required int baseSeed,
}) {
  final rng = math.Random(baseSeed);
  const colors = <String>[
    '#1e1e1e',
    '#e03131',
    '#2f9e44',
    '#1971c2',
    '#f08c00',
    'transparent',
  ];

  for (var trial = 0; trial < trials; trial++) {
    final inFlight = <_NetworkEnvelope>[];
    final peers = <_NetworkPeer>[];

    void enqueue(_NetworkPeer sender, MiDrawChange change) {
      for (final target in peers) {
        if (identical(target, sender)) {
          continue;
        }
        // Round-trip through JSON to verify wire-format fidelity during fuzz.
        final wire = MiDrawChange.fromJson(change.toJson());
        inFlight.add(_NetworkEnvelope(target: target, change: wire));
        if (rng.nextDouble() < 0.2) {
          inFlight.add(_NetworkEnvelope(target: target, change: wire));
        }
      }
    }

    for (var i = 0; i < clientCount; i++) {
      peers.add(
        _NetworkPeer(
          name: 'C$i',
          seed: baseSeed + trial * 100 + i * 17,
          initialClock: 1000 + i * 500,
          onEmit: enqueue,
        ),
      );
    }

    var nextElementNum = 0;
    final heldEdits = <(_NetworkPeer peer, String id)>[];

    void performRandomAction(_NetworkPeer peer) {
      final controller = peer.controller;
      final active = controller.scene.elements
          .where((e) => !e.isDeleted)
          .toList(growable: false);
      final roll = rng.nextInt(100);

      if (active.isEmpty || roll < 28) {
        // Add a new element (occasionally sharing an explicit colliding index).
        final id = '${peer.name}-el-${nextElementNum++}';
        final index = rng.nextDouble() < 0.25 ? 'a1' : null;
        controller.addElement(
          ExcalidrawRectangleElement(
            id: id,
            x: rng.nextInt(400).toDouble(),
            y: rng.nextInt(400).toDouble(),
            width: 80,
            height: 50,
            strokeColor: colors[rng.nextInt(colors.length - 1)],
            backgroundColor: colors[rng.nextInt(colors.length)],
            seed: rng.nextInt(10000),
            index: index,
            updated: peer.clock,
          ),
        );
      } else if (roll < 50) {
        final target = active[rng.nextInt(active.length)];
        controller.moveElements(
          <String>[target.id],
          dx: (rng.nextInt(41) - 20).toDouble(),
          dy: (rng.nextInt(41) - 20).toDouble(),
        );
      } else if (roll < 64) {
        final target = active[rng.nextInt(active.length)];
        controller
          ..selectElement(target.id)
          ..setBackgroundColor(colors[rng.nextInt(colors.length)]);
      } else if (roll < 74) {
        final target = active[rng.nextInt(active.length)];
        controller
          ..selectElement(target.id)
          ..setStrokeColor(colors[rng.nextInt(colors.length - 1)]);
      } else if (roll < 82) {
        final target = active[rng.nextInt(active.length)];
        controller
          ..selectElement(target.id)
          ..deleteSelectedElements();
      } else if (roll < 90) {
        controller.undo();
      } else if (roll < 96) {
        controller.redo();
      } else {
        // Hold an active local edit to test deferred remote convergence.
        final target = active[rng.nextInt(active.length)];
        controller.beginLocalEdit(<String>[target.id]);
        heldEdits.add((peer, target.id));
      }
    }

    for (var step = 0; step < stepsPerTrial; step++) {
      final peer = peers[rng.nextInt(peers.length)];
      performRandomAction(peer);

      // Deliver a random subset of in-flight messages out of order.
      if (inFlight.isNotEmpty && rng.nextDouble() < 0.7) {
        inFlight.shuffle(rng);
        final batchSize = 1 + rng.nextInt(math.min(3, inFlight.length));
        for (var b = 0; b < batchSize; b++) {
          final envelope = inFlight.removeLast();
          envelope.target.controller.applyRemoteChange(envelope.change);
        }
      }

      // Occasionally release held local edits.
      if (heldEdits.isNotEmpty && rng.nextDouble() < 0.35) {
        final idx = rng.nextInt(heldEdits.length);
        final held = heldEdits.removeAt(idx);
        held.$1.controller.endLocalEdit(<String>[held.$2]);
      }
    }

    // Release all remaining active local edits and drain every in-flight delta.
    for (final held in heldEdits) {
      held.$1.controller.endLocalEdit(<String>[held.$2]);
    }
    heldEdits.clear();

    inFlight.shuffle(rng);
    while (inFlight.isNotEmpty) {
      final envelope = inFlight.removeLast();
      envelope.target.controller.applyRemoteChange(envelope.change);
    }

    // Final anti-entropy full-state sync (simulates reconnect catch-up when a
    // local edit was held while a higher remote delta arrived earlier).
    for (var round = 0; round < 2; round++) {
      for (var i = 0; i < peers.length; i++) {
        for (var j = 0; j < peers.length; j++) {
          if (i == j) {
            continue;
          }
          peers[j].controller.applyRemoteElements(
            peers[i].controller.scene.elements,
          );
        }
      }
    }

    final expected = _snapshot(peers[0].controller);
    _expectValidOrderedIndices(peers[0].controller);
    for (var i = 1; i < peers.length; i++) {
      expect(
        _snapshot(peers[i].controller),
        equals(expected),
        reason: 'trial=$trial peer=${peers[i].name}',
      );
      _expectValidOrderedIndices(peers[i].controller);
    }

    for (final peer in peers) {
      peer.controller.dispose();
    }
  }
}

void main() {
  group('MiDrawController convergence fuzz tests (T4.07)', () {
    test('2 clients converge under shuffled, duplicated deltas, undo/redo, '
        'and held local edits', () {
      _runControllerFuzz(
        clientCount: 2,
        trials: 25,
        stepsPerTrial: 30,
        baseSeed: 7007,
      );
    });

    test('3 clients converge under shuffled, duplicated deltas, undo/redo, '
        'and held local edits', () {
      _runControllerFuzz(
        clientCount: 3,
        trials: 25,
        stepsPerTrial: 30,
        baseSeed: 8008,
      );
    });
  });
}
