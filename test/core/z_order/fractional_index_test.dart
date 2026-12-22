import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/src/core/core.dart';

void main() {
  group('Fractional indexing (T3.08)', () {
    test('matches canonical fractional-indexing examples', () {
      expect(generateKeyBetween(null, null), equals('a0'));
      expect(generateKeyBetween(null, 'a0'), equals('Zz'));
      expect(generateKeyBetween('a0', null), equals('a1'));
      expect(generateKeyBetween('a0', 'a1'), equals('a0V'));
      expect(generateKeyBetween('a0V', 'a1'), equals('a0l'));
      expect(generateKeyBetween('Zz', 'a0'), equals('ZzV'));
      expect(generateKeyBetween('a0', 'a0V'), equals('a0G'));
      expect(generateKeyBetween('a0', 'a2'), equals('a1'));
    });

    test('maintains strict ASCII order across 100 repeated splits', () {
      var left = 'a0';
      const right = 'a1';
      for (var i = 0; i < 100; i++) {
        final mid = generateKeyBetween(left, right);
        expect(isValidFractionalIndex(mid), isTrue);
        expect(left.compareTo(mid), lessThan(0));
        expect(mid.compareTo(right), lessThan(0));
        left = mid;
      }
    });

    test('generateNKeysBetween generates strictly ordered keys', () {
      final initial = generateNKeysBetween(null, null, 5);
      expect(initial.length, equals(5));
      for (var i = 1; i < initial.length; i++) {
        expect(initial[i - 1].compareTo(initial[i]), lessThan(0));
      }

      final before = generateNKeysBetween(null, initial.first, 3);
      expect(before.length, equals(3));
      expect(before.last.compareTo(initial.first), lessThan(0));

      final between = generateNKeysBetween(initial[1], initial[2], 4);
      expect(between.length, equals(4));
      expect(initial[1].compareTo(between.first), lessThan(0));
      expect(between.last.compareTo(initial[2]), lessThan(0));
      for (var i = 1; i < between.length; i++) {
        expect(between[i - 1].compareTo(between[i]), lessThan(0));
      }

      final after = generateNKeysBetween(initial.last, null, 3);
      expect(after.length, equals(3));
      expect(initial.last.compareTo(after.first), lessThan(0));
    });

    test('validates order keys and rejects invalid inputs', () {
      expect(isValidFractionalIndex('a0'), isTrue);
      expect(isValidFractionalIndex('a0V'), isTrue);
      expect(isValidFractionalIndex('Zz'), isTrue);
      expect(isValidFractionalIndex(null), isFalse);
      expect(isValidFractionalIndex(''), isFalse);
      expect(isValidFractionalIndex('a00'), isFalse);
      expect(() => generateKeyBetween('a1', 'a0'), throwsArgumentError);
      expect(() => generateKeyBetween('a0', 'a0'), throwsArgumentError);
    });
  });
}
