import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('RoughRandom', () {
    test('matches roughjs@4.6.4 oracle across all 12 reference seeds', () {
      final refFile = File('spikes/s04_rough_part1/rng_reference.json');
      if (!refFile.existsSync()) {
        markTestSkipped('Spike RNG reference file not present.');
        return;
      }

      final decoded =
          jsonDecode(refFile.readAsStringSync()) as Map<String, dynamic>;
      expect(decoded.length, 12);

      for (final entry in decoded.entries) {
        final seed = int.parse(entry.key);
        final expected = (entry.value as List<dynamic>)
            .map((e) => (e as num).toDouble())
            .toList();

        final rng = RoughRandom(seed);
        for (var i = 0; i < expected.length; i++) {
          final actual = rng.next();
          expect(
            actual,
            expected[i],
            reason: 'Mismatch for seed $seed at draw $i',
          );
          expect(actual, greaterThanOrEqualTo(0.0));
          expect(actual, lessThan(1.0));
        }
      }
    });

    test('is deterministic for identical non-zero seeds', () {
      final a = RoughRandom(1337);
      final b = RoughRandom(1337);

      for (var i = 0; i < 100; i++) {
        expect(a.next(), b.next());
      }
    });

    test('handles seed == 0 deterministically', () {
      final a = RoughRandom(0);
      final b = RoughRandom(0);
      final one = RoughRandom(1);

      for (var i = 0; i < 50; i++) {
        final valA = a.next();
        expect(valA, b.next());
        expect(valA, one.next());
        expect(valA, greaterThanOrEqualTo(0.0));
        expect(valA, lessThan(1.0));
      }
    });

    test('stays within [0.0, 1.0) for extreme 32-bit seeds', () {
      for (final seed in [-2147483648, -1, 1, 2147483647]) {
        final rng = RoughRandom(seed);
        for (var i = 0; i < 100; i++) {
          final value = rng.next();
          expect(value.isNaN, isFalse);
          expect(value, greaterThanOrEqualTo(0.0));
          expect(value, lessThan(1.0));
        }
      }
    });
  });
}
