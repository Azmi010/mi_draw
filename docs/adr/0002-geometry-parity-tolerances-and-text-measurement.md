# ADR-0002: Geometry Parity Tolerances, SVG Rounding Boundary, & Text Measurement Strategy

- **Status:** Accepted
- **Date:** 2026-11-27
- **Related Spikes:** [rough-part1.md](../spikes/rough-part1.md), [rough-part2.md](../spikes/rough-part2.md), [perfect-freehand.md](../spikes/perfect-freehand.md), [text-measurement.md](../spikes/text-measurement.md), [binding-elbow.md](../spikes/binding-elbow.md)

## Context

`PRD.md` specifies that `mi_draw` targets **identical geometry within small tolerances**, not pixel-for-pixel equality. Phase 0 needed to quantify realistic tolerances per geometry category and decide how text shaping/measurement differences between browser Canvas2D and Flutter `TextPainter` are handled.

## Decision

1. **Official Geometry Tolerance Matrix (vs `@excalidraw/excalidraw@0.18.1` Oracle):**
   - **PRNG (`RoughRandom.next()`):** `0.0` (exact match across Dart VM, `dart2js`, `dart2wasm`).
   - **Rough.js op commands (`line`, `linearPath`, `curve`, `rectangle`, `ellipse`, `diamond`, fills `hachure`/`cross-hatch`/`zigzag`/`solid`):** CI tolerance `<= 1e-6 px` (observed `<= 2.84e-14 px` from IEEE-754 operation order differences between V8 and Dart).
   - **`perfect-freehand` outline:** CI tolerance `<= 1e-6 px` (observed `<= 2.84e-14 px`).
   - **Binding & Elbow Arrow:** `<= 1e-6 px` for coordinates/headings/A* routing, and `<= 1e-2 px` specifically for numerical bezier / rotated ellipse solvers.
   - **SVG Rounding:** Keep coordinates unrounded in `core/` and `CustomPainter`; apply 2-decimal rounding (`TO_FIXED_PRECISION`) only when serializing SVG path strings (`T1.36`).
2. **Text Strategy — Preserve & Trust Stored Dimensions on Load:**
   - When loading `.excalidraw` files and rendering in viewer mode (`v0.1+`), **always use `element.width` and `element.height` stored in JSON** (unless corrupt/`0` in malformed files); **do not auto-remeasure on scene load**.
   - Compute text height analytically: `lineCount * fontSize * lineHeight`, and draw each line at explicit vertical offset `i * (fontSize * lineHeight)`.
   - **Do not use `StrutStyle(forceStrutHeight: true)`** in `TextPainter` or `EditableText` (spike `S0.7` observed up to `12.0 px` error on `Comic Shanns Mono`). Use `TextStyle(height: lineHeight)` / `StrutStyle.disabled` + `TextLeadingDistribution.even`.
   - For `Nunito` (`fontFamily == 6`), use `FontWeight.w500` to match Excalidraw `v0.18.1`.
   - Re-measuring text in the editor (`v0.2+`) **only** runs when the user actively edits text, changes `fontSize`/`fontFamily`/`lineHeight`, or resizes a container (`v0.3`).
3. **Text Tolerances & Exceptions:**
   - Analytic height (`lineCount * fontSize * lineHeight`): `0.0 px` (raw `TextPainter.height`: `<= 0.5 px`/line due to Skia integer pixel rounding).
   - Latin width for the **3 bundled TTF fonts** (`Nunito w500`, `Lilita One`, `Comic Shanns Mono`): `<= 0.5 px` / `<= 0.5%` (observed `<= 0.051 px` across Android, iOS, Web, macOS).
   - **Excluded from pixel width parity:** unbundled fonts (`Excalifont`, `Virgil`, `Helvetica`, `Cascadia`, `Liberation Sans`), CJK text (`Xiaolai SC`), and Emoji (`Segoe UI Emoji`).

## Rationale

- Re-measuring all text elements when opening a file would shift bound arrow anchors, container-bound text, and line-wrap points—especially when OS fallback fonts are used (`3.6%–58.5%` discrepancy measured in `S0.7`).
- Deferring 2-decimal rounding to the SVG serializer preserves sub-pixel `Canvas` path accuracy while matching oracle SVG output.

## Consequences

- Geometry golden tests (`T0.07`, `T1.39`, `T3.18`) use strict thresholds (`1e-6 px`, `1e-2 px` for iterative solvers), while text golden tests validate analytic height + bundled TTF widths and exclude fallback/CJK/Emoji text.
- `README.md` (`T1.42`) explicitly documents that unbundled fonts render with fallback fonts while preserving stored dimensions.
