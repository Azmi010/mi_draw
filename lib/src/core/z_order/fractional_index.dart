/// Base-62 digits ordered by ASCII code point (`'0' < '9' < 'A' < 'Z' < 'a' < 'z'`).
const String fractionalIndexDigits =
    '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';

const String _zero = '0';
const String _smallestInteger = 'A00000000000000000000000000';
const String _integerZero = 'a0';

int _getIntegerLength(String head) {
  final code = head.codeUnitAt(0);
  if (code >= 0x61 && code <= 0x7a) {
    // 'a'..'z' -> length 2..27
    return code - 0x61 + 2;
  }
  if (code >= 0x41 && code <= 0x5a) {
    // 'A'..'Z' -> length 27..2
    return 0x5a - code + 2;
  }
  throw ArgumentError.value(head, 'head', 'Invalid order key head.');
}

String _getIntegerPart(String key) {
  final integerPartLength = _getIntegerLength(key[0]);
  if (integerPartLength > key.length) {
    throw ArgumentError.value(key, 'key', 'Invalid order key: too short.');
  }
  return key.substring(0, integerPartLength);
}

void _validateOrderKey(String key) {
  if (key == _smallestInteger) {
    throw ArgumentError.value(key, 'key', 'Invalid order key: $key.');
  }
  final i = _getIntegerPart(key);
  final f = key.substring(i.length);
  if (f.endsWith(_zero)) {
    throw ArgumentError.value(
      key,
      'key',
      'Invalid order key (trailing zero): $key.',
    );
  }
}

/// Computes the fractional midpoint strictly between [a] and [b] (`a < b`)
/// using base-62 digits. Pass `null` for [b] when appending after [a].
String _midpoint(String a, String? b) {
  const digits = fractionalIndexDigits;
  if (b != null && a.compareTo(b) >= 0) {
    throw ArgumentError('Expected "$a" < "$b".');
  }
  if (a.endsWith(_zero) || (b != null && b.endsWith(_zero))) {
    throw ArgumentError('Trailing zero in fractional part.');
  }
  if (b != null) {
    var n = 0;
    while (n < b.length) {
      final charA = n < a.length ? a[n] : _zero;
      if (charA == b[n]) {
        n++;
      } else {
        break;
      }
    }
    if (n > 0) {
      final restA = n < a.length ? a.substring(n) : '';
      return b.substring(0, n) + _midpoint(restA, b.substring(n));
    }
  }

  final digitA = a.isNotEmpty ? digits.indexOf(a[0]) : 0;
  final digitB = b != null ? digits.indexOf(b[0]) : digits.length;
  if (digitB - digitA > 1) {
    final midDigit = ((digitA + digitB) / 2).round();
    return digits[midDigit];
  } else {
    if (b != null && b.length > 1) {
      return b.substring(0, 1);
    } else {
      final tailA = a.length > 1 ? a.substring(1) : '';
      return digits[digitA] + _midpoint(tailA, null);
    }
  }
}

/// Increments a validated integer part string, returning `null` on overflow.
String? _incrementInteger(String x) {
  const digits = fractionalIndexDigits;
  final chars = x.substring(1).split('');
  var head = x[0];
  var carry = true;
  for (var i = chars.length - 1; carry && i >= 0; i--) {
    final d = digits.indexOf(chars[i]) + 1;
    if (d == digits.length) {
      chars[i] = _zero;
    } else {
      chars[i] = digits[d];
      carry = false;
    }
  }
  if (carry) {
    if (head == 'Z') {
      return _integerZero;
    }
    if (head == 'z') {
      return null;
    }
    final h = String.fromCharCode(head.codeUnitAt(0) + 1);
    if (h.compareTo('a') > 0) {
      chars.add(_zero);
    } else {
      chars.removeLast();
    }
    head = h;
  }
  return head + chars.join();
}

/// Decrements a validated integer part string, returning `null` on underflow.
String? _decrementInteger(String x) {
  const digits = fractionalIndexDigits;
  final chars = x.substring(1).split('');
  var head = x[0];
  var borrow = true;
  for (var i = chars.length - 1; borrow && i >= 0; i--) {
    final d = digits.indexOf(chars[i]) - 1;
    if (d == -1) {
      chars[i] = digits[digits.length - 1];
    } else {
      chars[i] = digits[d];
      borrow = false;
    }
  }
  if (borrow) {
    if (head == 'a') {
      return 'Z${digits[digits.length - 1]}';
    }
    if (head == 'A') {
      return null;
    }
    final h = String.fromCharCode(head.codeUnitAt(0) - 1);
    if (h.compareTo('Z') < 0) {
      chars.add(digits[digits.length - 1]);
    } else {
      chars.removeLast();
    }
    head = h;
  }
  return head + chars.join();
}

/// Generates a base-62 fractional order key that sorts strictly between [a]
/// and [b] using ASCII code-point order (`a < key < b`).
///
/// Matches the `fractional-indexing` algorithm used by Excalidraw:
/// - `generateKeyBetween(null, null)` -> `'a0'`
/// - `generateKeyBetween(null, 'a0')` -> `'Zz'`
/// - `generateKeyBetween('a0', null)` -> `'a1'`
/// - `generateKeyBetween('a0', 'a1')` -> `'a0V'`
String generateKeyBetween(String? a, String? b) {
  if (a != null) {
    _validateOrderKey(a);
  }
  if (b != null) {
    _validateOrderKey(b);
  }
  if (a != null && b != null && a.compareTo(b) >= 0) {
    throw ArgumentError('Expected "$a" < "$b".');
  }
  if (a == null) {
    if (b == null) {
      return _integerZero;
    }
    final ib = _getIntegerPart(b);
    final fb = b.substring(ib.length);
    if (ib == _smallestInteger) {
      return ib + _midpoint('', fb);
    }
    if (ib.compareTo(b) < 0) {
      return ib;
    }
    final res = _decrementInteger(ib);
    if (res == null) {
      throw StateError('Cannot decrement any more from "$ib".');
    }
    return res;
  }
  if (b == null) {
    final ia = _getIntegerPart(a);
    final fa = a.substring(ia.length);
    final i = _incrementInteger(ia);
    return i ?? (ia + _midpoint(fa, null));
  }
  final ia = _getIntegerPart(a);
  final fa = a.substring(ia.length);
  final ib = _getIntegerPart(b);
  final fb = b.substring(ib.length);
  if (ia == ib) {
    return ia + _midpoint(fa, fb);
  }
  final i = _incrementInteger(ia);
  if (i == null) {
    throw StateError('Cannot increment any more from "$ia".');
  }
  if (i.compareTo(b) < 0) {
    return i;
  }
  return ia + _midpoint(fa, null);
}

/// Generates [n] strictly increasing fractional order keys between [a] and [b].
List<String> generateNKeysBetween(String? a, String? b, int n) {
  if (n <= 0) {
    return const <String>[];
  }
  if (n == 1) {
    return <String>[generateKeyBetween(a, b)];
  }
  if (b == null) {
    var c = generateKeyBetween(a, null);
    final result = <String>[c];
    for (var i = 1; i < n; i++) {
      c = generateKeyBetween(c, null);
      result.add(c);
    }
    return result;
  }
  if (a == null) {
    var c = generateKeyBetween(null, b);
    final result = <String>[c];
    for (var i = 1; i < n; i++) {
      c = generateKeyBetween(null, c);
      result.add(c);
    }
    return result.reversed.toList();
  }
  final mid = n ~/ 2;
  final c = generateKeyBetween(a, b);
  return <String>[
    ...generateNKeysBetween(a, c, mid),
    c,
    ...generateNKeysBetween(c, b, n - mid - 1),
  ];
}

/// Returns `true` if [key] is a syntactically valid fractional order key.
bool isValidFractionalIndex(String? key) {
  if (key == null || key.isEmpty) {
    return false;
  }
  try {
    _validateOrderKey(key);
    return true;
  } on Object {
    return false;
  }
}
