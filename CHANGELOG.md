## 0.2.0

* **Interactive Editor & Gesture Arena (v0.2):**
  * Explicit `MiDrawGestureSurface` / `MiDrawGestureRecognizer` (`55 ms` / `22 dp` touch buffer, `2->1` finger pan lock, zero-delay mouse/stylus, hybrid palm rejection) and `MiDrawCanvas`.
  * Drawing tools: `rectangle`, `ellipse`, `diamond` (with live preview, `Shift` aspect-ratio lock, `Alt` center expansion), multi-point `line` & `arrow`, `freedraw` with stylus pressure, `hand` pan, and `MiDrawZoomControls`.
  * Hit-testing, single/multi-selection (`Shift+click`), marquee selection, and transform handles (`44 dp` touch targets) for move, proportional/center resize, and snapped rotation.
  * Synchronized inline `MiDrawTextOverlay` supporting zoom/rotation transforms, `autoResize` & wrapping, dual keyboard avoidance, and Indonesian/CJK/emoji IME composing.
  * Property panels (`MiDrawColorPanel`, `MiDrawStylePanel`, `MiDrawTextPanel`), delete/duplicate, `excalidraw/clipboard` copy/cut/paste, and image insertion (`insertImage`).
  * One-handed `MiDrawMobileToolbar` (`>= 44 dp` targets, pinned Undo/Redo & Style, contextual Duplicate/Delete bar), `MiDrawConfig` / `MiDrawTheme` (`light`, `dark`, `system`), and desktop keyboard shortcuts.
* **Sync-Compatible History & Performance:**
  * Pure-Dart `Store`, `PropDelta`, `ElementsChange`, `AppStateChange`, and `History` with `CaptureUpdateAction` (`immediately`, `eventually`, `never`) grouping pointer/text gestures into single undo steps.
  * Rendering optimizations (`ShapeCache.drawablesFor` & `boundsFor`, $O(N)$ `elementsInZOrder` fast-path, `Paint`/color reuse, zero-rebuild pan/zoom via `viewportProvider`), achieving `< 16.67 ms` `p50` on entry-level Android and `0%` over-budget on Chrome Web.

## 0.1.0

* **Core & Serialization (v0.1):**
  * Pure-Dart Excalidraw v2 scene model (`Scene`, `AppState`, `BinaryFiles`, `rectangle`, `ellipse`, `diamond`, `line`, `arrow`, `freedraw`, `text`, `image`, `frame`) with opaque preservation of unknown properties and unrendered types (`embeddable`, `iframe`, `magicframe`).
  * Legacy v1 → v2 restoration and repair (`SceneRestore`), validated with 100% round-trip pass across the 32-file `.excalidraw` corpus.
  * Seeded deterministic `RoughGenerator`, `ArrowheadGeometry`, and `perfect-freehand` outline generation matching `@excalidraw/excalidraw@0.18.1` (`<= 1e-6 px` across corpus drawables and freehand outlines, with recorded exceptions for multi-point linear `getElementBounds` and M3 arrow-bound text).
* **Renderer, Viewer & Export:**
  * `CustomPainter` rendering pipeline (`ScenePainter`) with lazy per-element `ShapeCache` (LRU eviction), viewport culling, z-order fractional indexing, opacity, rotation, roundness, grid, and light/dark themes.
  * Bundled verified `.ttf` fonts (`Nunito` w500, `Lilita One`, `Comic Shanns Mono`) with OS fallback for unbundled fonts (`Excalifont`, `Virgil`, `Xiaolai SC`, etc.).
  * Interactive `MiDrawViewer` (touch/mouse pan, pinch/wheel/trackpad zoom, fit-to-content) and `MiDrawController` (`loadFromJson`, `toJson`, `exportSvg`, `exportPng`).
  * Updated `example/` app supporting loading `.excalidraw` JSON/samples, viewing, and exporting PNG (2x), SVG, and JSON.

## 0.0.1

* Initial package reservation release for `mi_draw`.
