# Geometry Parity Report (`T5.04`)

- **Date:** 2026-12-28
- **Reference oracle:** `@excalidraw/excalidraw@0.18.1` (`a2ec2889babf7d2295469c6d90ebe77fae57df84`)
- **Corpus:** 36 `.excalidraw` scenes (`test/fixtures/01_*.excalidraw`–`36_*.excalidraw`, matrix in [MATRIX.md](../test/fixtures/MATRIX.md)) + 1 `.excalidrawlib`
- **Measurement tool:** `dart run tool/measure_geometry_parity.dart`
- **Golden tests:** `test/corpus_geometry_golden_test.dart`, `test/arrow_frame_group_golden_test.dart` (47 / 47 passed)

## 1. Corpus Expansion (`32 -> 36` fixtures)

Added four new `.excalidraw` fixtures covering M3–M5 features and previously untested rough.js combinations:

| # | File | Coverage Added |
|---:|---|---|
| 33 | `33_arrow_elbow_segments_and_labels.excalidraw` | Elbow arrow with `fixedSegments`, mixed arrowheads (`bar`/`triangle`/`dot`/`diamond`), dashed curved arrow |
| 34 | `34_frames_nested_groups_and_zorder.excalidraw` | Multiple frames with nested `groupIds`, cross-group fractional indices, mixed fills & opacity |
| 35 | `35_future_unknown_elements_and_fields.excalidraw` | Future unknown element type (`future_chart`), unknown `appState` option, custom element property preservation |
| 36 | `36_rotated_multi_shapes_and_dashed_fills.excalidraw` | Rotated negative-coord shapes with `dashed`/`dotted` strokes, `hachure`/`cross-hatch`/`zigzag`/`solid` fills, `roughness: 2` |

## 2. Measured Error vs. Approved Tolerances (`NFR-02` / `ADR-0002`)

| Metric | Samples | Max Observed Error | Approved Tolerance (`NFR-02`) | Worst Fixture / Element | Status |
|---|---:|---:|---:|---|---|
| `absoluteCoords` (`[x1, y1, x2, y2, cx, cy]`) | `1,506` values | `0.000e+0 px` | `<= 1e-6 px` | exact | PASS |
| `elementBounds` (`[minX, minY, maxX, maxY]`) | `1,004` values | `2.842e-14 px` | `<= 1e-6 px` | `03_ellipses_basic/ell-tall-rot` | PASS |
| `sceneBounds` | `84` values | `2.842e-14 px` | `<= 1e-6 px` | `03_ellipses_basic` | PASS |
| Rough `Drawable` op coordinates (all types) | `34,538` coords | `2.842e-14 px` | `<= 1e-6 px` | `08_arrows_arrowheads/ah-3` | PASS |
| Arrow `Drawable` op coordinates (`16` arrows) | `2,096` coords | `2.842e-14 px` | `<= 1e-6 px` | `08_arrows_arrowheads/ah-3` | PASS |
| Elbow arrow op coordinates (`2` elbow arrows) | included above | `0.000e+0 px` | `<= 1e-6 px` | exact | PASS |
| Ellipse `Drawable` op coordinates | `11,936` coords | `1.421e-14 px` | `<= 1e-6 px` | `ellipse` | PASS |
| Rectangle / Diamond / Line op coordinates | `20,506` coords | `0.000e+0 px` | `<= 1e-6 px` | exact | PASS |
| `perfect-freehand` outline points | `162` points | `7.105e-15 px` | `<= 1e-6 px` | `12_freedraw_real_pressure/fd-pressure` | PASS |
| `perfect-freehand` SVG path string | `3` elements | `3 / 3` exact match | exact | — | PASS |

Total elements verified: **`317` oracle elements** across **`36` fixtures** (+ **`1` opaque future element** preserved intentionally in `35_future_unknown_elements_and_fields`).

## 3. Parity Bugs Caught & Fixed During `T5.04`

Expanding the corpus with fixture `36_rotated_multi_shapes_and_dashed_fills` exposed three parity gaps against Excalidraw `v0.18.1` `packages/excalidraw/scene/Shape.ts` in [excalidraw_rough_adapter.dart](../lib/src/core/rough/excalidraw_rough_adapter.dart):

1. **`continuousPath: true` missing for rounded rectangles, rounded diamonds, and elbow arrows:**
   At `roughness: 2` (`cartoonist`), Excalidraw still passes `continuousPath = true` to `generateRoughOptions`, forcing `preserveVertices: true` (`Shape.ts:342,394,451`). Without it, `rot-rect-dash` drifted by `25.06 px` and `rot-dia-zig` drifted by `29.80 px`.
2. **Unclosed `line` elements were filled:**
   `hasFill` previously filled every non-arrow element with a non-transparent `backgroundColor`. Excalidraw only fills `line` elements when `isPathALoop(element.points)` is `true` (`distance <= 8 / zoomValue`, `Shape.ts:106`). `rot-line-multi` previously emitted 2 op sets instead of 1.
3. **Closed sharp `line` elements now use `generator.polygon` when filled** (`Shape.ts:456`), matching upstream behavior.

## 4. Documented Exceptions

- **Opaque / future elements (`embeddable`, `iframe`, `magicframe`, `future_chart`):** intentionally preserved on round-trip and not rendered (`PRD §11`). Excalidraw `v0.18.1` drops unknown future types such as `future_chart`.
- **Multi-point linear bounds & arrow-bound text coordinates:** Excalidraw computes multi-point linear bounds from Rough.js ops rather than raw `points`; their `drawables` themselves are verified strictly (`<= 2.842e-14 px`).
- **Unbundled fonts / CJK / Emoji & PNG pixel rasterization:** excluded per `ADR-0002` and `ADR-0003`; stored `width`/`height` are always preserved.

## 5. How to Reproduce

```bash
# Regenerate oracle files for the full corpus
node tool/oracle/oracle.mjs

# Run exact parity measurement
dart run tool/measure_geometry_parity.dart

# Run golden test suites
flutter test test/corpus_geometry_golden_test.dart test/arrow_frame_group_golden_test.dart
```
