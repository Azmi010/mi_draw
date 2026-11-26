# Spike S0.6: Perfect-Freehand Port & Outline Comparison

- **Status:** Completed
- **Date:** 2026-11-26
- **Goal:** Port `perfect-freehand@1.2.0` (MIT) and Excalidraw's `getFreeDrawSvgPath` options to pure Dart (`spikes/s06_freehand/perfect_freehand.dart`), and verify exact outline polygon parity against the Excalidraw `v0.18.1` oracle.

---

## 1. Decision & Architecture Fit

**Decision:** **Self-port `perfect-freehand@1.2.0` into `lib/src/core/freehand/`** (pure Dart, MIT attribution in `NOTICE` / `THIRD_PARTY_LICENSES`).

**Rationale:**
- Existing pub.dev `perfect_freehand` (`^2.5.2+1`) pulls in `flutter` SDK (`dart:ui`), violating `lib/src/core/`'s strict Flutter-free boundary (`T0.04`).
- Upstream `perfect-freehand@1.2.0` is ~200 LOC of pure 2D vector arithmetic; self-porting avoids external dependencies and guarantees exact behavioral match with Excalidraw `v0.18.1`.

---

## 2. Excalidraw `v0.18.1` Integration Details

In `packages/excalidraw/renderer/renderElement.ts`:
- **Stroke options:** `size = strokeWidth * 4.25`, `thinning = 0.6`, `smoothing = 0.5`, `streamline = 0.5`, `easing = (t) => Math.sin((t * Math.PI) / 2)`, `last = !!element.lastCommittedPoint`.
- **Missing pressure fallback:** When `simulatePressure` is `false` and `element.pressures` is shorter than `element.points` (or empty), `element.pressures[i]` is `undefined`; `perfect-freehand` converts `undefined` pressure to `0.25` at index `0` and `0.5` at indices `>= 1`.
- **`restore()` behavior on load:** Excalidraw's `data/restore.ts` resets `lastCommittedPoint` to `null` when restoring `.excalidraw` files and drops invisibly small 1×1 freedraw dots (`fd-dot-1pt` in our suite). Live drawing in `v0.2` uses `lastCommittedPoint != null` once a stroke finishes (`last: true`), so both `last: false` (via oracle) and `last: true` (directly against `perfect-freehand@1.2.0`) were tested.
- **Closed-loop freedraw fills:** Handled separately in `Shape.ts` via `simplify(points, 0.75)` + `RoughGenerator.curve` with `stroke: "none"`, which relies on `S0.4`/`S0.5` rather than `perfect-freehand`.

---

## 3. Comparison Results

Prototype: [spikes/s06_freehand/perfect_freehand.dart](../../spikes/s06_freehand/perfect_freehand.dart)
Comparison harness: [spikes/s06_freehand/compare_oracle.dart](../../spikes/s06_freehand/compare_oracle.dart)

| Check | Scope | Result | Outline Points | Max Diff |
|---|---|---|---:|---:|
| **Excalidraw `v0.18.1` Oracle (`freedraw_suite`)** | 9 active elements (2-pt, short stroke `< size`, sharp reversals, in-progress, `strokeWidth` `1`/`2`/`4`, real pressure, empty pressures fallback, closed loop) | 9 / 9 matched (100%) | 518 | `1.42e-14` |
| **Direct `perfect-freehand@1.2.0` (`last: !!lastCommittedPoint`)** | All 10 elements including 1-pt dot (`fd-dot-1pt`, 44 pts) & `last: true` end caps | 10 / 10 matched (100%) | 562 | `2.84e-14` |
| **Corpus `11_freedraw_simulated_pressure`** | `fd-open`, `fd-closed` | 2 / 2 matched (100%) | — | `3.55e-15` |
| **Corpus `12_freedraw_real_pressure`** | `fd-pressure` (`simulatePressure: false`) | 1 / 1 matched (100%) | — | `7.11e-15` |

---

## 4. Risks & Follow-Ups

- **SVG Path Quadratic Midpoint String Formatting:** Excalidraw's `getSvgPathFromStroke` formats SVG `Q` commands using `TO_FIXED_PRECISION` regex (`2` decimal places). When rendering in `lib/src/render/`, `CustomPainter` `Path` should build `quadraticBezierTo` directly from the unrounded `outline` points (`maxDiff ~ 1e-14`), and SVG export (`T1.36`) should apply the 2-decimal precision formatter only at string serialization time.
- **Next step (`S0.7`):** Benchmark and compare Flutter `TextPainter` layout metrics against Excalidraw's stored `width`/`height` and canvas text measurements across candidate fonts.
