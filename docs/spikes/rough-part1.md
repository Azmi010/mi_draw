# Spike S0.4: Rough.js Part 1 (Seeded RNG, Lines, and Curves)

- **Status:** Completed
- **Date:** 2026-11-26
- **Goal:** Port `roughjs@4.6.4` seeded PRNG, `line`, `linearPath`, and `curve` generators to pure Dart, compare geometry outputs against the Excalidraw `v0.18.1` oracle across at least 10 seeds, and decide whether to port ourselves or adopt an existing pub.dev package.

---

## 1. Decision: Self-Port vs Existing pub.dev Package

**Decision:** **Port `roughjs@4.6.4` ourselves into pure Dart (`lib/src/core/rough/`),** with MIT license attribution in `NOTICE` / `THIRD_PARTY_LICENSES`.

**Reasons:**
1. **Architecture boundary (`core/` must be Flutter-free):** The maintained pub.dev port `rough_flutter` (`0.1.2`) directly depends on the `flutter` SDK (`dart:ui`), so it cannot be used inside `lib/src/core/` without violating the pure-Dart isolation rule (`T0.04`). The older `rough` package is unmaintained from pre-null-safety Dart 2.
2. **Version parity with `roughjs@4.6.4`:** Excalidraw `v0.18.1` (`Shape.ts`) relies on `roughjs@4.6.4` options and APIs such as `preserveVertices`, `disableMultiStroke`, `fillShapeRoughnessGain`, and `RoughGenerator.path()` (used by elbow arrows). Self-porting guarantees 1:1 option semantics and exact parity.
3. **Exact determinism:** With our own port, we control 32-bit integer wrap behavior in the PRNG across both Dart VM and Dart Web (`dart2js`).

---

## 2. Seeded PRNG Findings (`RoughRandom`)

In `roughjs@4.6.4/bin/math.js`, `Random.next()` is:
```js
((2 ** 31 - 1) & (this.seed = Math.imul(48271, this.seed))) / 2 ** 31
```

Key implementation detail for Dart VM & Web parity:
- JavaScript `Math.imul(48271, seed)` wraps at 32-bit signed two's complement and mutates `this.seed` to that wrapped signed 32-bit integer before masking `& 0x7fffffff`.
- In Dart (`spikes/s04_rough_part1/rough_part1.dart`), computing `final int product = 48271 * seed; seed = product.toSigned(32); return (seed & 0x7fffffff) / 2147483648.0;` stays strictly within 48 bits (`48271 * 2^31 ≈ 1.04e14 < 2^53`), avoiding IEEE-754 precision loss on `dart2js` while matching 32-bit signed wrap semantics on Dart VM.

---

## 3. Oracle Comparison Results (12 Seeds)

Prototype code: [spikes/s04_rough_part1/rough_part1.dart](../../spikes/s04_rough_part1/rough_part1.dart)
Comparison harness: [spikes/s04_rough_part1/compare_oracle.dart](../../spikes/s04_rough_part1/compare_oracle.dart)

| Check | Scope | Result | Max Diff |
|---|---|---|---|
| **Seeded PRNG (Dart VM)** | 12 seeds (`1, 7, 42, 1337, 65535, 123456789, 223456789, 423456789, 987654321, 1234567890, 2147483647, -42`) × 50 draws = 600 draws vs `roughjs@4.6.4` | 600/600 matched | `0.0` |
| **Seeded PRNG (`dart2js -O2`)** | Same 12 seeds × 50 draws = 600 draws compiled to JS and run in Node | 600/600 matched | `0` |
| **12-seed Excalidraw Oracle Suite** | 36 elements (`12` 2-pt lines, `12` 4-pt `linearPath`, `12` 4-pt `curve`; roughness `0/1/2`; `solid`/`dashed`/`dotted`) vs Excalidraw `v0.18.1` oracle | 36/36 elements (270 ops) matched | `0.0` |
| **Corpus Fixture `07_lines_multi_point`** | `line-2pt`, `line-sharp`, `line-curved` vs `test/fixtures/oracle/07_lines_multi_point.oracle.json` | 3/3 elements matched | `0.0` |

---

## 4. Risks & Follow-Ups

- **`seed == 0`:** Upstream `Random` falls back to `Math.random()` when `seed == 0`. Excalidraw scenes always assign non-zero integer seeds; our `core/` wrapper should ensure deterministic handling if `seed == 0` ever appears in hand-crafted JSON.
- **Next step (`S0.5`):** Extend the pure-Dart prototype to `ellipse`, `polygon`, rounded `rectangle`, and pattern fills (`hachure`, `cross-hatch`, `zigzag`, `solid`) and verify against the corpus oracle.
