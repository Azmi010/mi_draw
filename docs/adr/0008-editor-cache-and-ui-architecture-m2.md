# ADR-0008: M2 Editor Rendering Cache, Gesture-Grouped History, & Optional UI Overlay Config

- **Status:** Accepted
- **Date:** 2026-12-11
- **Milestone:** M2 (`v0.2` Basic Editor, `T2.01`–`T2.34`)
- **Related Docs:** [baseline.md](../benchmarks/baseline.md), [ADR-0004](0004-lazy-shape-cache-and-viewport-culling.md), [ADR-0005](0005-explicit-canvas-gesture-arena-and-text-overlay.md), [ADR-0006](0006-sync-compatible-delta-history-and-schema-migration.md)

## Context

During **M2 (`v0.2`)**, `mi_draw` evolved from a read-only viewer (`MiDrawViewer`) into a full interactive editor (`MiDrawCanvas`, `MiDrawController`, gesture arena, inline text editor, property panels, undo/redo history, and mobile toolbar). Real-device profiling (`T2.33`) and end-to-end widget testing (`T2.28`, `T2.30`, `T2.31`) revealed three architectural requirements:

1. **Eliminating UI-thread overhead during 60 fps pan/zoom (`NFR-01`):** Even with `ShapeCache` enabled, `T1.40`/`T2.33` profiling on entry-level `android-arm` (`SM A135F`) showed `build p50 = 11.17 ms` because `generateElementDrawables` was still invoked before cache lookup, `elementsInZOrder` re-sorted all elements every frame, `boundsFor` performed LRU unlink/relink on every culling check, and `MiDrawCanvas` rebuilt its entire widget tree on every `viewportController` tick.
2. **Gesture-grouped undo/redo without 60 fps stack bloat (`T2.26`–`T2.27`):** Continuous pointer drags (move, resize, rotate), opacity slider drags, and inline text typing emit dozens of intermediate mutations per second that must collapse into a single undoable step.
3. **Composable UI overlays without breaking bare-canvas hosts (`T2.28`, `T2.30`):** Host apps need both a zero-boilerplate configured editor (`MiDrawConfig` + `MiDrawTheme`) and the ability to embed a bare `MiDrawCanvas` with custom toolbars/panels.

## Decision

1. **Full Drawable + Bounds Caching & Zero-Rebuild Pan/Zoom (`lib/src/render/`):**
   - `ShapeCache.drawablesFor` caches both `Drawable` metadata (`shape`, `options`) and converted `ui.Path` lists, bypassing `generateElementDrawables` completely on cache hits.
   - `ShapeCache.boundsFor` fast-paths unrotated shapes (`Bounds.fromLTWH`) and avoids LRU map mutations while below capacity.
   - `ScenePainter` dispatches directly to static `paintElement` helpers (`ShapePainter`, `LinearPainter`, `FreeDrawPainter`), uses an $O(N)$ zero-allocation fast-path in `elementsInZOrder`, reuses a single synchronous `Paint` with a bounded hex color cache in `paintDrawable`, and listens to `viewportController` via `repaint` + `viewportProvider` so `MiDrawCanvas` does not rebuild widgets during pan/zoom.
2. **Explicit `CaptureUpdateAction` Gesture Grouping (`T2.27`):**
   - Mutating methods on `MiDrawController` accept `CaptureUpdateAction` (`immediately`, `eventually`, `never`).
   - Drag ticks (move, resize, rotate, marquee, opacity slider, and inline text typing) mutate the live scene with `eventually` and commit once via `commitHistory()` / `bumpElementsVersion()` on pointer-up or text commit. Cancelling a gesture restores pre-gesture state without polluting `undoStack`, and cancelling a newly created empty text element uses `never` (0 undo entries).
3. **Optional `MiDrawConfig` Overlays & Pinned One-Handed Mobile Toolbar (`T2.28`, `T2.30`):**
   - `MiDrawCanvas.config` is optional (`null` renders bare canvas; non-null `MiDrawConfig` syncs `viewMode`, applies `MiDrawTheme` (`light`/`dark`/`system`) to both `ScenePainter` and overlay `Theme`, and renders `MiDrawMobileToolbar` / `MiDrawZoomControls`).
   - `MiDrawMobileToolbar` pins `Undo`/`Redo` on the left and `Lock`/`Style` on the right of a horizontally scrollable middle tool strip (`>= 44 dp` targets), with upward-opening `MiDrawStylePanel` and contextual `Duplicate`/`Delete` pills above the bar.

## Consequences

- **Performance (`NFR-01`):** On entry-level Android (`SM A135F`), `500`-element pan/zoom `total p50` improved from `24.665 ms` (`T1.40`) to `13.008 ms` (cold) and `13.665 ms` (warm), with `0%` of frames exceeding `16.67 ms` in both `build` (`p95 = 10.517 ms`) and `raster` (`p95 = 10.056 ms`) during warm sweeps.
- **Sync Readiness (`M4`):** Separating `CaptureUpdateAction.never` and `eventually` in `MiDrawController` prepares `applyRemoteChanges` (`T4.05`) without refactoring editor gestures.
- **API Ergonomics:** Existing bare `MiDrawCanvas(controller: ...)` integrations remain 100% backward compatible while `MiDrawConfig` provides a batteries-included editor experience.
