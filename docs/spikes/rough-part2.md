# Spike S0.5: Rough.js Part 2 (Ellipse, Polygon, and Fill Patterns)

- **Status:** Completed
- **Date:** 2026-11-26
- **Goal:** Port `roughjs@4.6.4` `ellipse`, `polygon`, sharp `rectangle`, and pattern/solid fillers (`hachure`, `cross-hatch`, `zigzag`, `solid`)—including `hachure-fill` scanline polygon filling and `points-on-curve` curve flattening—to pure Dart, and verify exact geometric parity per fill type against the Excalidraw `v0.18.1` oracle.

---

## 1. Implementation Findings & Subtle JS/Excalidraw Details

Prototype code: [spikes/s05_rough_part2/rough_part2.dart](../../spikes/s05_rough_part2/rough_part2.dart)
Comparison script: [spikes/s05_rough_part2/compare_oracle.dart](../../spikes/s05_rough_part2/compare_oracle.dart)

Key nuances required for 1:1 parity with Excalidraw `v0.18.1` (`Shape.ts`) and `roughjs@4.6.4`:
1. **PRNG Consumption Order:** In `roughjs`, `outline` is always generated *before* `fill` (so `outline` advances `options.randomizer` first), even though `fill` is pushed into `Drawable.sets` before `outline`. Furthermore, `HatchFiller` (`cross-hatch`), `ZigZagFiller`, and `RoughGenerator.curve` solid fills shallow-copy `options` and **share the same `randomizer` instance** across passes.
2. **JavaScript `Math.round` vs Dart `double.round()`:** `hachure-fill` calls `Math.round(ce.x)` when emitting scanline endpoints. In JS, `Math.round(-0.5)` evaluates to `-0` (toward $+\infty$), whereas Dart `(-0.5).round()` evaluates to `-1`. Using `(x + 0.5).floorToDouble()` matches JS `Math.round` exactly across rotated negative coordinates.
3. **Diamond Vertex Coordinates:** Excalidraw's `getDiamondPoints` (`element/bounds.ts`) uses `topX = Math.floor(width / 2) + 1` and `rightY = Math.floor(height / 2) + 1` (not `width / 2` / `height / 2`) before passing points to `generator.polygon`.
4. **Excalidraw `Shape.ts` Rough Options:**
   - `ellipse` sets `curveFitting = 1`.
   - `hachureGap` is explicitly fixed to `strokeWidth * 4` and `fillWeight` to `strokeWidth / 2`, so dashed/dotted `strokeWidth + 0.5` adjustments do not alter fill spacing.
   - `adjustRoughness` reduces roughness for small shapes (`minSize < 20 || maxSize < 50`, except rounded shapes with `minSize >= 15`).
5. **Closed-Loop Curve Fills:** `RoughGenerator.curve` flattens the spline via `curveToBezier` + `pointsOnBezierCurves(..., 10, (1 + roughness) / 2)` before passing the polygon to `patternFillPolygons`.

---

## 2. Oracle Comparison Results

### 2.1 10-Seed Fill & Shape Matrix (`fills_10seeds.excalidraw`: 120 Elements, 12,496 Ops)

Every combination of 10 seeds × 4 fill styles × 3 shape types (`rectangle`, `ellipse`, `diamond`), across `roughness` `0/1/2` and `strokeWidth` `1/2`, was compared against Excalidraw `v0.18.1` oracle outputs:

| Fill Style | Elements Matched | Total Ops Compared | Max Coordinate Diff |
|---|---:|---:|---:|
| `hachure` | 30 / 30 (100%) | 2,616 | `1.42e-14` |
| `cross-hatch` | 30 / 30 (100%) | 4,536 | `2.84e-14` |
| `zigzag` | 30 / 30 (100%) | 4,384 | `1.42e-14` |
| `solid` | 30 / 30 (100%) | 960 | `1.42e-14` |

| Shape Type | Elements Matched | Max Coordinate Diff |
|---|---:|---:|
| `rectangle` (sharp) | 40 / 40 (100%) | `2.84e-14` |
| `ellipse` | 40 / 40 (100%) | `2.84e-14` |
| `diamond` (sharp `polygon`) | 40 / 40 (100%) | `2.84e-14` |

### 2.2 Corpus Fixture Spot-Check (`test/fixtures/oracle/`)

Checked 13 elements across `03_ellipses_basic`, `04_diamonds_basic`, `05_fills_all_styles` (including closed-loop curved `fill-loop-line` with `hachure`), and `06_strokes_and_roughness` (including `tiny-shape` 12×12):
- **Result:** `13 / 13` elements matched (`572` ops), `maxDiff = 1.42e-14`.

---

## 3. Risks & Follow-Ups

- **Rounded shapes (`generator.path`):** Rounded rectangles (`roundness: {type: 1|3}`), rounded diamonds (`roundness: {type: 2}`), and elbow arrows use `RoughGenerator.path(d, options)` (`path-data-parser` + `points-on-path` + `svgPath` + `_bezierTo`), which is ~500 LOC in JS and should be ported in M1 (`T1.15`–`T1.16`) and verified against the oracle with the same tolerance (`< 1e-9` or `0.01` px).
- **Floating-point rounding:** `maxDiff ~ 2.8e-14` comes strictly from IEEE-754 trigonometric/scanline operation ordering between V8 and Dart VM; this is 12 orders of magnitude tighter than any practical tolerance (`1e-6` or `1e-3`).
- **Next step (`S0.6`):** Port `perfect-freehand@1.2.0` and compare freedraw outline points against the oracle.
