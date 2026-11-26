# Spike S0.1: Excalidraw Reference Version & Module Porting Map

- **Status:** Completed
- **Date:** 2026-11-26
- **Goal:** Pin the Excalidraw reference version for the oracle and schema compatibility, and map all upstream modules (`element`, `math`, `scene/renderer`, `history/store`, `binding`, `restore`, `export`, `library`, `fonts`, and supporting core modules) with their sizes and porting order into `mi_draw`.

---

## 1. Pinned Reference Version

| Item | Pinned Value | Notes |
|---|---|---|
| Reference npm package | `@excalidraw/excalidraw@0.18.1` | Latest stable tag at the time of S0.1 |
| GitHub tag & commit | `v0.18.1` (`a2ec2889babf7d2295469c6d90ebe77fae57df84`) | Repository `excalidraw/excalidraw` |
| Document schema version | `VERSIONS.excalidraw = 2` | From `packages/excalidraw/constants.ts` |
| Library schema version | `VERSIONS.excalidrawLibrary = 2` | From `packages/excalidraw/constants.ts` |
| Geometry & rendering dependencies | `roughjs@4.6.4`, `perfect-freehand@1.2.0`, `points-on-curve@1.0.1` | Used by `scene/Shape.ts` & `renderer/renderElement.ts` |
| Structure & export dependencies | `fractional-indexing@3.2.0`, `open-color@1.9.1`, `pako@2.0.3`, `png-chunk-text@1.0.0`, `png-chunks-encode@1.0.0`, `png-chunks-extract@1.0.0` | Used for z-order, palette, and PNG/SVG scene embedding |

### Notes on the `v0.18.1` Monorepo Layout

In `v0.18.1`, `packages/` contains three packages (`math`, `utils`, `excalidraw`), where all domain modules (`element/`, `scene/`, `renderer/`, `data/`, `fonts/`, `history.ts`, `store.ts`, `change.ts`) still live inside `packages/excalidraw/` (prior to the post-`0.18.1` split into `@excalidraw/element` and `@excalidraw/common`). Line counts below cover non-test `.ts`/`.tsx`/`.js` source files at tag `v0.18.1`.

---

## 2. Module Inventory, Sizes, and Mapping to `mi_draw`

`mi_draw` boundary rules:
- `lib/src/core/` — Pure Dart; **must not** import `package:flutter` or `dart:ui`.
- `lib/src/render/` — `Path` conversion, `CustomPainter`, `TextPainter`, image cache, PNG/SVG export.
- `lib/src/editor/` — Interactive tools, gesture arena, toolbar, property panel, text editor overlay.

### 2.1 Summary by Area (S0.1 Scope)

| S0.1 Area | Upstream Source (`v0.18.1`) | Files | LOC | Target in `mi_draw` | Milestone |
|---|---|---:|---:|---|---|
| **math** | `packages/math/*` | 15 | 1,543 | `lib/src/core/math/` | M1 |
| **utils** | `packages/utils/*` (`geometry/shape.ts`, `collision.ts`, `bbox.ts`, `withinBounds.ts`, `export.ts`) | 8 | 1,230 | `core/geometry/` + `render/export/` | M1–M2 |
| **element** (core & geometry) | `packages/excalidraw/element/` (excluding binding, elbowArrow, and web UI) | 24 | 10,673 | `core/model/`, `core/geometry/`, `core/hit_test/` | M1–M2 |
| **binding** (& advanced arrows) | `element/binding.ts`, `element/elbowArrow.ts`, `element/heading.ts`, `element/flowchart.ts` | 4 | 5,458 | `core/binding/`, `core/arrow/` | M3 |
| **element** (web-specific UI) | `element/textWysiwyg.tsx`, `element/ElementCanvasButtons.tsx`, `element/embeddable.ts` | 3 | 1,237 | `editor/` (native text overlay); `embeddable` preserved as opaque data only | M1–M2 |
| **scene / renderer** | `packages/excalidraw/scene/*` (13 files, 2,603 LOC) + `renderer/*` (8 files, 3,915 LOC) | 21 | 6,518 | `core/` (`Scene`, `Shape` options, zoom/scroll) + `render/` (`Path`, painters, cache) | M1–M2 |
| **restore & json** | `data/restore.ts` (813), `data/json.ts` (156), `data/types.ts` (59), `data/url.ts` (36), `scene/normalize.ts` (15) | 5 | 1,079 | `core/serialization/` | M1 |
| **export** | `scene/export.ts` (558), `renderer/staticSvgScene.ts` (744), `data/encode.ts` (413), `data/blob.ts` (496), `data/image.ts` (69), `utils/export.ts` (213) | 6 | 2,493 | `render/export/` (PNG/SVG) + `core/serialization/` (JSON & v1.0 scene embed) | M1, M4, M5 |
| **history / store / sync** | `history.ts` (210), `store.ts` (443), `change.ts` (1,569), `data/reconcile.ts` (118), `fractionalIndex.ts` (410), `emitter.ts` (51) | 6 | 2,801 | `core/history/`, `core/sync/`, `core/scene/` | M2–M4 |
| **library** | `data/library.ts` (978) + related blob helpers | 1 | 978 | `core/library/` (parser/serializer) + `editor/library/` | M3 |
| **fonts** | `packages/excalidraw/fonts/*` (TS metadata & loader, excluding `.woff2` assets) | 14 | 2,531 | `core/model/font_family.dart` (enums/metrics) + `render/fonts/` | M1 |
| **Core supporting modules (top-level)** | `types.ts`, `appState.ts`, `constants.ts`, `colors.ts`, `random.ts`, `points.ts`, `zindex.ts`, `snapping.ts`, `groups.ts`, `frame.ts`, `clipboard.ts`, `align.ts`, `distribute.ts`, `laser-trails.ts`, `animated-trail.ts`, `utils.ts` | 16 | 7,362 | `core/` + `render/snaps/` + `editor/clipboard/` | M1–M4 |

> **External dependencies note:** `roughjs@4.6.4` and `perfect-freehand@1.2.0` live in `node_modules` and are excluded from the LOC counts above. Both are spiked in `S0.4`–`S0.6` and ported to `lib/src/core/rough/` and `lib/src/core/freehand/` as pure geometry/point generators without `dart:ui`.

### 2.2 Key File Breakdown per Module

1. **`packages/math` (15 files, 1,543 LOC)** → `lib/src/core/math/`
   - `curve.ts` (282), `point.ts` (231), `ellipse.ts` (230), `segment.ts` (174), `vector.ts` (145), `types.ts` (140), `range.ts` (82), `polygon.ts` (72), `angle.ts` (50), `line.ts` (38), `utils.ts` (33), `triangle.ts` (28), `rectangle.ts` (23).
2. **`packages/utils` (8 files, 1,230 LOC)** → `lib/src/core/geometry/` & `lib/src/render/export/`
   - `geometry/shape.ts` (541), `withinBounds.ts` (228), `export.ts` (213), `collision.ts` (136), `bbox.ts` (72).
3. **`packages/excalidraw/element/` (31 files, 17,243 LOC)** → split across:
   - *Model & Mutation (`core/`):* `types.ts` (412), `newElement.ts` (793), `mutateElement.ts` (196), `typeChecks.ts` (338), `utils.ts` (355), `sortElements.ts` (120), `elementLink.ts` (102), `image.ts` (146), `cropElement.ts` (625).
   - *Geometry, Bounds, Hit-test, Transform (`core/`):* `bounds.ts` (1,025), `resizeElements.ts` (1,545), `linearElementEditor.ts` (1,824), `transformHandles.ts` (341), `collision.ts` (312), `resizeTest.ts` (287), `dragElements.ts` (286), `sizeHelpers.ts` (231), `distance.ts` (123), `containerCache.ts` (33).
   - *Text (`core/` + `render/` + `editor/`):* `textWrapping.ts` (568), `textElement.ts` (521), `textMeasurements.ts` (224); `textWysiwyg.tsx` (730) is not ported directly (replaced by Flutter `EditableText` overlay per `S0.11`).
   - *Binding & Elbow Arrow (`core/`, v0.3):* `elbowArrow.ts` (2,280), `binding.ts` (2,261), `flowchart.ts` (715), `heading.ts` (202).
   - *Unrendered / React UI:* `embeddable.ts` (444 — preserve JSON properties only), `ElementCanvasButtons.tsx` (63), `showSelectedShapeActions.ts` (19).
4. **`packages/excalidraw/scene/` (13 files, 2,603 LOC) & `renderer/` (8 files, 3,915 LOC)**:
   - *Scene (`core/` & `render/`):* `Shape.ts` (603 — rough options & arrowheads), `Scene.ts` (455), `selection.ts` (250), `Renderer.ts` (167), `types.ts` (155), `scrollbars.ts` (124), `scroll.ts` (91), `ShapeCache.ts` (86), `comparisons.ts` (44), `zoom.ts` (35), `normalize.ts` (15), `export.ts` (558).
   - *Renderer (`render/`):* `interactiveScene.ts` (1,232), `renderElement.ts` (1,070), `staticSvgScene.ts` (744), `staticScene.ts` (480), `renderSnaps.ts` (207), `helpers.ts` (75), `renderNewElementScene.ts` (66), `roundRect.ts` (41).
5. **`packages/excalidraw/data/` (16 files, 4,720 LOC)**:
   - *Core:* `restore.ts` (813), `json.ts` (156), `reconcile.ts` (118), `encode.ts` (413), `library.ts` (978 — parser/serializer portion), `blob.ts` (496 — blob normalization/decoding), `image.ts` (69), `types.ts` (59), `url.ts` (36).
   - *Not ported (web-app specific / external collab / non-goals):* `transform.ts` (791 — diagram/mermaid builder), `ai/types.ts` (300), `filesystem.ts` (104), `encryption.ts` (93), `EditorLocalStorage.ts` (51), `resave.ts` (41).
6. **`packages/excalidraw/fonts/` (14 files, 2,531 LOC)**:
   - `Fonts.ts` (491), `ExcalidrawFontFace.ts` (209), `FontMetadata.ts` (150), plus per-font definitions (`Excalifont`, `Nunito`, `Lilita`, `ComicShanns`, `Virgil`, `Xiaolai`, etc.).
   - `subset/` (9 files, 4,750 LOC — HarfBuzz/WOFF2 WASM subsetting) is **not ported**; `mi_draw` relies on Flutter `TextPainter` with original upstream TTF/OTF files verified in `S0.8`.
7. **Not Ported (Out of PRD Scope)**:
   - `components/` (158 files, 32,361 LOC — React UI, replaced by Flutter widgets in `editor/`).
   - `actions/` (37 files, 7,317 LOC — React action/shortcut dispatch layer, re-implemented as `MiDrawController` methods and Flutter shortcuts; underlying domain logic comes from `align.ts`, `distribute.ts`, `zindex.ts`, `groups.ts`, `frame.ts`).
   - `hooks/`, `context/`, `subset/`, `excalidraw-app/`.

---

## 3. Recommended Porting Order

Ordered by module dependencies and [TASKS.md](../../TASKS.md) milestones, progressing from pure-Dart `core/` to `render/` and `editor/`.

### Stage 0 — Phase 0: Spikes & Oracle (`S0.2`–`S0.15`)
1. `S0.2`–`S0.3`: Build the Node oracle harness pinned to `@excalidraw/excalidraw@0.18.1` and assemble a 30+ `.excalidraw` test corpus.
2. `S0.4`–`S0.8`: Spike `roughjs@4.6.4`, `perfect-freehand@1.2.0`, `TextPainter` text measurement, and upstream font license verification.
3. `S0.9`–`S0.15`: Spike `CustomPainter` performance, gesture arena, text overlay, `binding`/`elbowArrow` algorithms, `restore` migration cases, and `history`/`delta` architecture.

### Stage 1 — M1 (`v0.1`): Core & Viewer (Read-only + Basic Export)
1. **Foundations & Math (`core/`):** `constants`, `colors` (`open-color`), `random` (seeded PRNG), `packages/math` (`point`, `vector`, `angle`, `line`, `segment`, `rectangle`, `ellipse`, `polygon`, `curve`).
2. **Models & Serialization (`core/`):** `element/types`, `element/typeChecks`, `appState`, `BinaryFiles`, `data/json`, `data/restore`, `scene/normalize`, plus opaque preservation of unknown properties and element types.
3. **Geometry & Bounds (`core/`):** `element/bounds`, `utils/bbox`, `points`, `shapes` (`ROUNDNESS` corner radius), `Scene` (read-only container).
4. **Sketch Generators (`core/`):** seeded RNG + `roughjs@4.6.4` + `points-on-curve@1.0.1` + `perfect-freehand@1.2.0` + `scene/Shape.ts` (`generateRoughOptions`, arrowhead geometry).
5. **Render & Viewer (`render/`):** generator output to `Path` conversion, `ShapeCache` (keyed by `version` + `seed`), `renderElement`, `staticScene`, `FontMetadata` + verified font loader, `textWrapping` + `TextPainter`, `dataURL` image decoder, viewport culling, `zoom`/`scroll` + pan/zoom viewer widget.
6. **Basic Export (`render/`):** `staticSvgScene` (SVG) and `scene/export` (PNG rasterization via `PictureRecorder`).

### Stage 2 — M2 (`v0.2`): Basic Editor
7. **Mutation & Factories (`core/`):** `mutateElement` (`version`, `versionNonce`, `updated`), `newElement`, `sizeHelpers`, `sortElements`.
8. **Hit-Testing & Selection (`core/`):** `utils/collision`, `utils/geometry/shape`, `element/collision`, `element/distance`, `transformHandles`, `resizeTest`, `scene/selection`.
9. **Transforms & Editing (`core/` + `editor/`):** `dragElements`, `resizeElements`, `linearElementEditor` (multi-point non-binding), `textElement` + `textMeasurements`, `clipboard` (`excalidraw/clipboard`).
10. **History & Deltas (`core/`):** `emitter`, `change.ts` (`Delta`, `ElementsChange`, `AppStateChange`), `store.ts`, `history.ts`.
11. **Interaction & UI (`editor/`):** `interactiveScene` + `renderNewElementScene`, gesture arena router, basic drawing tools, `EditableText` overlay, compact mobile toolbar & property panel, desktop keyboard shortcuts.

### Stage 3 — M3 (`v0.3`): Advanced Editor
12. **Binding & Arrows (`core/`):** `element/binding` (2,261 LOC), `element/heading`, `element/elbowArrow` (2,280 LOC), `flowchart`, container text labels (`containerCache`, bound text).
13. **Structure, Snapping & Extra Tools (`core/` + `render/`):** `fractionalIndex` (`fractional-indexing@3.2.0`) + `zindex`, `groups`, `frame` (clip & label), `elementLink`, `align`, `distribute`, `snapping` (1,425 LOC) + `renderSnaps`, `cropElement`, eraser.
14. **Library (`core/` + `editor/`):** `data/library` + `data/blob` for `.excalidrawlib`.

### Stage 4 — M4 (`v0.4`): Sync-Ready
15. **Reconcile & Collaboration (`core/` + `render/`):** `data/reconcile` (`version` & `versionNonce` tie-break), `fractionalIndex` conflict validation, throttled `onChange` deltas, sync-aware history, `laser-trails`/`animated-trail` + participant cursor overlay, view-only mode, advanced export options.

### Stage 5 — M5 (`v1.0`): Stabilization
16. **Scene Embedding (`core/` + `render/`):** `data/encode` (`pako` deflate/inflate + PNG `tEXt`/`iTXt` chunks and SVG metadata matching `png-chunks-*`).

---

## 4. Key Findings & Implications for Upcoming Spikes

1. **Highest `core/` complexity concentrates in 6 files:** `elbowArrow.ts` (2,280 LOC), `binding.ts` (2,261 LOC), `linearElementEditor.ts` (1,824 LOC), `change.ts` (1,569 LOC), `resizeElements.ts` (1,545 LOC), and `snapping.ts` (1,425 LOC). Deferring binding and elbow arrows to `v0.3` (preceded by `S0.12`) keeps `v0.1` and `v0.2` deliverables focused.
2. **External `roughjs` and `perfect-freehand` dependencies:** Since both live in `node_modules` rather than `packages/excalidraw/`, the `S0.2` oracle should export intermediate geometry (path commands/points from `Shape.ts` and `generateFreeDrawShape`) so `S0.4`–`S0.6` can validate exact geometric parity in isolation.
3. **Upstream font assets:** `v0.18.1` stores subsetted `.woff2` font chunks (e.g., `Xiaolai` split into dozens of chunks). Per PRD font policy, `S0.8` must audit and fetch original upstream TTF/OTF files rather than converting `.woff2` chunks.
