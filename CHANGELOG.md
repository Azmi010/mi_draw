## 0.4.0

* **Sync-Ready Delta Protocol & Reconciliation (v0.4):**
  * Versioned `mi_draw/delta` envelope (`MiDrawChange`, `MiDrawElementDelta`, `MiDrawChangeSource`) and delta specification (`docs/sync-delta-spec.md`) (`T4.01`).
  * Throttled outbound `onChange` listener/callback (`DeltaThrottler`) emitting committed and interactive deltas without echo loops (`T4.02`).
  * Pure-Dart deterministic `reconcileElements` / `reconcileDeltas` (`version` wins, lower `versionNonce` tie-breaks) and deterministic fractional index repair (`orderAndRepairFractionalIndices`) (`T4.03`–`T4.04`).
  * Fixed equal-`(version, versionNonce)` convergence tie-break in `shouldDiscardRemoteElement` so locally repaired colliding fractional indices always converge across peers on anti-entropy sync.
  * `applyRemoteChange` / `applyRemoteElements` protecting active local edits (`beginLocalEdit` / `endLocalEdit`, inline text editing, uncommitted drags) (`T4.05`).
  * Sync-aware history preserving peer edits across local undo/redo (`T4.06`).
  * Property and fuzz convergence tests (idempotency, commutativity, associativity, 2-client and 3-client network reordering/duplication/partition simulations) (`T4.07`).
* **View-Only Mode, Collaborator Overlays & Advanced Export:**
  * Documented and tested read-only view mode (`docs/view-mode.md`) allowing navigation, export, and live remote sync updates while blocking local mutations (`T4.08`).
  * Pure-Dart `MiDrawCollaborator` model and `CollaboratorOverlayPainter` layer on `MiDrawCanvas` rendering remote participant cursors, name badges, press indicators, and fading laser pointer trails (`T4.09`).
  * Advanced SVG/PNG export options: `exportScale`/`scale`, `elementIds`, `exportFrame`, `includeFrameBorder`, and `backgroundColor` (`T4.10`).
  * Serverless two-canvas local sync demo (`example/lib/local_sync_demo.dart`) with pause/resume partition queue, view-only toggle, and live remote cursors (`T4.11`).
  * Added [ADR-0010](docs/adr/0010-sync-reconciliation-and-collaborator-overlay.md) (`T4.12`).

## 0.3.0

* **Arrows, Bindings & Container Labels (v0.3):**
  * Arrow binding model, focus point & gap calculation, target element detection, and automatic arrow tracking on move/resize (`T3.01`–`T3.02`).
  * Sharp, round, and elbow arrow routing including fixed segments and manual segment editing (`T3.03`–`T3.05`).
  * Bound text labels on shapes and arrows (`containerId`) that follow their container and can be edited inline (`T3.06`).
* **Structure, Alignment & Snapping:**
  * Grouping, ungrouping, nested selection, and group-aware transforms (`T3.07`).
  * Fractional-index z-order actions (`bringToFront`, `bringForward`, `sendBackward`, `sendToBack`) preserved on round-trip (`T3.08`).
  * Frames with creation, renaming, membership, and clipping (`T3.09`).
  * Element locking and `link` support (`T3.10`), plus `align` and `distribute` helpers (`T3.11`).
  * Object snapping with visual snap guides (`T3.12`) and grid snapping (`T3.13`).
* **Tools & Library (`.excalidrawlib`):**
  * Eraser tool (`T3.14`) and interactive image cropping (`T3.15`).
  * Pure-Dart `.excalidrawlib` parser/serializer (`ExcalidrawLibrary`, `ExcalidrawLibraryItem`, `LibraryItemStatus`) with legacy v1 → v2 migration and opaque preservation of unknown fields/element types (`T3.16`).
  * `MiDrawLibraryPanel` with live hand-drawn `ScenePainter` thumbnails, tap-to-insert (reusing clipboard ID/group/binding remapping), add-selection-to-library, remove, and import/export callbacks (`T3.17`).
* **Verification:**
  * Golden geometry tests verifying arrow drawables (including elbow arrows), frame bounds/membership, and group common bounds against the `@excalidraw/excalidraw@0.18.1` oracle (`T3.18`).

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
