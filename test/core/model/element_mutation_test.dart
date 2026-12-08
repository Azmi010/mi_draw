import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

class _FixedRandom implements math.Random {
  _FixedRandom(this._values);

  final List<int> _values;
  var _index = 0;

  @override
  int nextInt(int max) {
    final value = _values[_index % _values.length];
    _index++;
    return value % max;
  }

  @override
  double nextDouble() => 0;

  @override
  bool nextBool() => false;
}

void main() {
  group('element_mutation', () {
    test('generateVersionNonce avoids excluded nonce on collision', () {
      final rng = _FixedRandom(<int>[42, 99]);
      expect(generateVersionNonce(random: rng, exclude: 42), 43);
      expect(generateVersionNonce(random: rng, exclude: 42), 99);
    });

    test('bumpElementVersion increments version, nonce, and updated', () {
      final rng = _FixedRandom(<int>[123456]);
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        width: 100,
        height: 50,
        version: 3,
        versionNonce: 111,
        updated: 1000,
      );

      final bumped = bumpElementVersion(rect, random: rng, now: () => 2500);
      expect(bumped.version, 4);
      expect(bumped.versionNonce, 123456);
      expect(bumped.updated, 2500);
      expect(bumped.id, 'r1');
      expect(bumped.width, 100);
    });

    test('bumpElementVersion works across all ExcalidrawElement subtypes', () {
      final rng = _FixedRandom(<int>[777]);
      int clock() => 9000;

      final elements = <ExcalidrawElement>[
        ExcalidrawRectangleElement(id: 'rect'),
        ExcalidrawEllipseElement(id: 'ellipse'),
        ExcalidrawDiamondElement(id: 'diamond'),
        ExcalidrawLineElement(id: 'line'),
        ExcalidrawArrowElement(id: 'arrow'),
        ExcalidrawFreedrawElement(id: 'freedraw'),
        ExcalidrawTextElement(id: 'text', text: 'hi'),
        ExcalidrawImageElement(id: 'image', fileId: 'f1'),
        ExcalidrawFrameElement(id: 'frame', name: 'Frame 1'),
        ExcalidrawOpaqueElement.fromJson(<String, Object?>{
          'id': 'embed',
          'type': 'embeddable',
          'version': 1,
          'versionNonce': 10,
          'updated': 5,
        }),
        RawExcalidrawElement(id: 'raw', rawType: 'custom'),
      ];

      for (final element in elements) {
        final bumped = bumpElementVersion(element, random: rng, now: clock);
        expect(bumped.version, element.version + 1);
        expect(bumped.versionNonce, 777);
        expect(bumped.updated, 9000);
        expect(bumped.runtimeType, element.runtimeType);
      }
    });

    test('mutateElement bumps metadata only when element changes', () {
      final rng = _FixedRandom(<int>[555]);
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 10,
        y: 20,
        versionNonce: 10,
        updated: 100,
      );

      // No-op update returns identical instance without bumping version.
      final unchanged = mutateElement(
        rect,
        (current) => current.copyWith(x: 10),
        random: rng,
        now: () => 200,
      );
      expect(identical(unchanged, rect), isTrue);
      expect(unchanged.version, 1);
      expect(unchanged.versionNonce, 10);
      expect(unchanged.updated, 100);

      // Actual update bumps version, versionNonce, and updated.
      final moved = mutateElement(
        rect,
        (current) => current.copyWith(x: 35),
        random: rng,
        now: () => 200,
      );
      expect(moved.x, 35);
      expect(moved.version, 2);
      expect(moved.versionNonce, 555);
      expect(moved.updated, 200);

      // bumpVersion: false preserves caller's version metadata.
      final remote = mutateElement(
        rect,
        (current) => current.copyWith(x: 99, version: 8, versionNonce: 888),
        bumpVersion: false,
      );
      expect(remote.x, 99);
      expect(remote.version, 8);
      expect(remote.versionNonce, 888);
      expect(remote.updated, 100);
    });

    test('softDeleteElement marks isDeleted and bumps version metadata', () {
      final rng = _FixedRandom(<int>[321]);
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        version: 2,
        versionNonce: 10,
        updated: 100,
      );

      final deleted = softDeleteElement(rect, random: rng, now: () => 500);
      expect(deleted.isDeleted, isTrue);
      expect(deleted.version, 3);
      expect(deleted.versionNonce, 321);
      expect(deleted.updated, 500);

      // Already-deleted element is returned unchanged.
      final alreadyDeleted = softDeleteElement(
        deleted,
        random: rng,
        now: () => 999,
      );
      expect(identical(alreadyDeleted, deleted), isTrue);
    });

    test('translateElement shifts x and y and no-ops on zero delta', () {
      final rect = ExcalidrawRectangleElement(
        id: 'r1',
        x: 10,
        y: 20,
        width: 50,
        height: 40,
      );
      final moved = translateElement(rect, dx: 15, dy: -5);
      expect(moved.x, 25);
      expect(moved.y, 15);
      expect(moved.width, 50);
      expect(moved.height, 40);

      final noop = translateElement(rect, dx: 0, dy: 0);
      expect(identical(noop, rect), isTrue);

      final line = ExcalidrawLineElement(
        id: 'l1',
        x: 100,
        y: 200,
        points: const <Point2D>[Point2D(0, 0), Point2D(30, 40)],
      );
      final movedLine = translateElement(line, dx: -10, dy: 20);
      expect(movedLine.x, 90);
      expect(movedLine.y, 220);
      expect(movedLine.points, line.points);
    });
  });
}
