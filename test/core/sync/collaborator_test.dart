import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

void main() {
  group('MiDrawCollaborator (T4.09)', () {
    test('defaults, visibility, copyWith, and value equality', () {
      final hidden = MiDrawCollaborator(
        id: 'u1',
        name: 'Alice',
        color: '#e03131',
      );
      expect(hidden.pointer, isNull);
      expect(hidden.laserTrail, isEmpty);
      expect(hidden.isLaserActive, isFalse);
      expect(hidden.isButtonDown, isFalse);
      expect(hidden.hasVisibleOverlay, isFalse);

      final visible = hidden.copyWith(
        pointer: const Point2D(10, 20),
        isButtonDown: true,
      );
      expect(visible.hasVisibleOverlay, isTrue);
      expect(visible.pointer, const Point2D(10, 20));
      expect(visible.isButtonDown, isTrue);
      expect(visible == hidden, isFalse);
      expect(visible, visible.copyWith());
      expect(visible.hashCode, visible.copyWith().hashCode);

      final cleared = visible.copyWith(clearPointer: true);
      expect(cleared.pointer, isNull);
      expect(cleared.hasVisibleOverlay, isFalse);
    });

    test(
      'laser trail visibility requires isLaserActive and stores unmodifiable '
      'copy',
      () {
        final mutable = <Point2D>[const Point2D(0, 0), const Point2D(10, 10)];
        final inactive = MiDrawCollaborator(
          id: 'u2',
          name: 'Bob',
          color: '#1971c2',
          laserTrail: mutable,
        );
        mutable.add(const Point2D(99, 99));

        expect(inactive.laserTrail, hasLength(2));
        expect(inactive.hasVisibleOverlay, isFalse);
        expect(
          () => inactive.laserTrail.add(const Point2D(5, 5)),
          throwsUnsupportedError,
        );

        final active = inactive.copyWith(isLaserActive: true);
        expect(active.hasVisibleOverlay, isTrue);
      },
    );
  });
}
