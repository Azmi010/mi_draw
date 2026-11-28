# ADR-0004: Lazy Per-Element `Path` Cache, Viewport Culling, & Render Layer Separation

- **Status:** Accepted
- **Date:** 2026-11-27
- **Related Spikes:** [perf-cache.md](../spikes/perf-cache.md), [sdk-and-web-renderer.md](../spikes/sdk-and-web-renderer.md)

## Context

`PRD.md` (`NFR-01`, `NFR-04`) targets **60 fps (`<= 16.67 ms`/frame)** on 500-element scenes, usability on 2,000-element scenes, and scene open time `< 300 ms`. Spike `S0.9` showed that building 500 elements eagerly on open takes `418 ms` on entry-level Android (`SM A135F`), and drawing all 2,000 elements simultaneously (`197,548` path verbs) without culling takes `24.40–389.94 ms` on iOS and Android.

## Decision

1. **Lazy Per-Element `ShapeCache` (`lib/src/render/`, `T1.30`):**
   - Cache fill and stroke `ui.Path` objects plus world bounding box per element keyed by `(element.id, element.version, element.seed)`.
   - **Do not build all `ui.Path` objects eagerly on `loadFromJson`:** generate only elements entering the viewport during `paint()`.
   - Enforce an LRU capacity limit (e.g., max `2,000` entries or a measured op-count budget) and invalidate immediately when `version`/`seed` changes or an element is deleted.
2. **Mandatory Viewport Culling (`T1.31`):**
   - Compute `visibleWorldRect` inflated by stroke/roughness padding and skip all elements whose bounding boxes do not intersect it.
   - Cache/reuse `ui.Paint` instances outside the element draw loop.
3. **Static & Interactive Layer Separation:**
   - Separate `StaticLayer` (scene elements, wrapped in `RepaintBoundary` when idle) from `InteractiveLayer` (selection, transform handles, new element preview, snap guides).
4. **`M5` Optimization Plan (`T5.02`):**
   - Add a lightweight spatial index (uniform grid / chunked bounds) to cut the $O(N)$ linear culling scan that still spends `~4–6 ms` on entry-level CPUs (`SM A135F`) for 2,000 elements.

## Rationale

- Caching 2,000 `ui.Path` objects adds only `~18.5 MB` RSS (`S0.9`), well within mobile budgets.
- Lazy generation keeps initial open time well below `300 ms` (only elements in the initial viewport are generated).
- Culling reduces `2000_culled_1x` `total p50` to `3.83 ms` (`iPhone`), `4.0–4.5 ms` (`Chrome`), and `15.73 ms` (`SM A135F`).

## Consequences

- `ShapeCache` lives entirely in `lib/src/render/` (as it stores `ui.Path`), while raw `OpSet` generators remain pure Dart in `lib/src/core/` (ADR-0001).
- Extremely zoomed-out 500/2,000-element scenes where all elements are visible at once may drop below 60 fps on low-end mobile GPUs (expected Skia/Impeller rasterization behavior for hundreds of thousands of verbs) — documented as expected behavior without excessive `saveLayer` usage.
