# ADR-0001: Pure-Dart `core/`, Excalidraw `v0.18.1` Reference, & Self-Ported Sketch Generators

- **Status:** Accepted
- **Date:** 2026-11-27
- **Related Spikes:** [porting-map.md](../spikes/porting-map.md), [rough-part1.md](../spikes/rough-part1.md), [rough-part2.md](../spikes/rough-part2.md), [perfect-freehand.md](../spikes/perfect-freehand.md), [binding-elbow.md](../spikes/binding-elbow.md)

## Context

`mi_draw` requires high compatibility with the Excalidraw format and geometry while keeping `lib/src/core/` free of `package:flutter` and `dart:ui` (`PRD.md`, `T0.04`). Meanwhile, Excalidraw relies on `roughjs` and `perfect-freehand`, which also have unofficial ports on `pub.dev` (`rough_flutter`, `perfect_freehand`).

## Decision

1. **Pin reference Excalidraw version to `@excalidraw/excalidraw@0.18.1`** (tag `v0.18.1`, commit `a2ec2889babf7d2295469c6d90ebe77fae57df84`, document schema `VERSIONS.excalidraw = 2`, library schema `VERSIONS.excalidrawLibrary = 2`), backed by a Node oracle harness (`esbuild` + Chrome `puppeteer-core` in `tool/oracle/`).
2. **Single `mi_draw` package with strict `lib/src/core/` isolation:**
   - `lib/src/core/` uses only standard Dart (no `package:flutter` or `dart:ui`), enforced automatically in CI (`T0.04`).
   - Geometry generators in `core/` output pure `OpSet` commands (`move`, `lineTo`, `bcurveTo`) and polygon points; `lib/src/render/` converts them into `ui.Path` and `Canvas` draw calls.
3. **Self-port `roughjs@4.6.4` and `perfect-freehand@1.2.0` into `lib/src/core/`** (MIT-licensed with attributions in `NOTICE` and `THIRD_PARTY_LICENSES`), **rather than** depending on third-party `pub.dev` packages.
4. **Deterministic seeded PRNG (`RoughRandom`):** Compute `(48271 * seed).toSigned(32)` and `(seed & 0x7fffffff) / 2147483648.0` so signed 32-bit overflow semantics are identical on Dart VM, `dart2js` (within IEEE-754 53-bit integer precision: `48271 * 2^31 ≈ 1.04e14 < 2^53`), and `dart2wasm`. Handle `seed == 0` deterministically if encountered in hand-authored JSON.

## Rationale

- `pub.dev` packages `rough_flutter` (`0.1.2`) and `perfect_freehand` (`^2.5.2+1`) directly import `package:flutter` / `dart:ui`, violating `core/` isolation.
- Excalidraw `v0.18.1` depends on specific `roughjs@4.6.4` details (`preserveVertices`, `disableMultiStroke`, `fillShapeRoughnessGain`, `RoughGenerator.path()` for rounded shapes and elbow arrows) as well as exact RNG consumption order and `Math.round(-0.5)` (`(x + 0.5).floorToDouble()` in Dart).
- Spike tests demonstrated `maxDiff = 0.0` (PRNG & line/curve), `<= 2.84e-14` (fills & basic shapes), and `<= 2.84e-14` (freedraw outlines).

## Consequences

- The ported `roughjs@4.6.4` and `perfect-freehand@1.2.0` code is maintained directly in this repository alongside golden regression tests against the `v0.18.1` oracle.
- Attribution files (`NOTICE`, `THIRD_PARTY_LICENSES`) must include MIT licenses for Excalidraw, `roughjs`, `perfect-freehand`, and other ported algorithms (`T0.05`).
- `RoughRandom` and `core/` modules must not rely on `identical(int, double)`, which differs between `dart2js` and `dart2wasm` (`S0.15`).
