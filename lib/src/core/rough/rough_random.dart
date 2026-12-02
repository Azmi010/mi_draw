/// Seeded PRNG matching `roughjs@4.6.4` (`bin/math.js`).
///
/// Uses a Park-Miller LCG with multiplier `48271` and 32-bit signed wrap
/// semantics (`Math.imul(48271, seed)` in JavaScript).
///
/// If [seed] is `0` (for example in hand-authored JSON), it is
/// deterministically normalized to `1` so output remains reproducible across
/// Dart VM, `dart2js`, and `dart2wasm`.
class RoughRandom {
  /// Creates a seeded PRNG initialized with [seed].
  RoughRandom(int seed) : seed = seed == 0 ? 1 : seed;

  /// Current internal 32-bit signed PRNG state.
  int seed;

  /// Returns the next pseudo-random `double` in `[0.0, 1.0)`.
  double next() {
    if (seed == 0) {
      seed = 1;
    }
    final product = 48271 * seed;
    seed = product.toSigned(32);
    return (seed & 0x7fffffff) / 2147483648.0;
  }
}
