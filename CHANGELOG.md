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
