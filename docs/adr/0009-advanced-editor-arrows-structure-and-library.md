# ADR-0009: M3 Advanced Editor — Arrows, Structure, Snapping, and Library

- **Status:** Accepted
- **Date:** 2026-12-23
- **Source:** Milestone M3 (`T3.01`–`T3.18`)

## Context

Milestone M3 (`v0.3`) expanded `mi_draw` from a basic shape editor into an advanced diagramming editor matching Excalidraw `v0.18.1`: bound/elbow arrows, container text labels, groups, fractional-index z-order, frames with clipping, object/grid snapping, eraser, image cropping, and `.excalidrawlib` reusable libraries.

## Decisions

1. **Pure-Dart Geometry & Structure in `lib/src/core/`:**
   - Arrow binding, focus/gap calculation, sharp/round/elbow routing, fixed-segment editing, group selection/remapping, fractional z-order indexing, frame membership, alignment/distribution, snapping geometry, and image crop math remain strictly in `lib/src/core/` with zero Flutter or `dart:ui` imports.
2. **Reuse Clipboard Remapping for `.excalidrawlib` Insertion (`T3.16`–`T3.17`):**
   - `ExcalidrawLibrary` and `ExcalidrawLibraryItem` live in `lib/src/core/serialization/library_codec.dart`, support v1 → v2 migration via `SceneRestore.restoreElements`, and preserve unknown fields/element types opaquely.
   - `MiDrawController.insertLibraryItem` delegates directly to `pasteFromClipboardData` (`T2.24`) so element IDs, seeds, group IDs, bindings, fractional indices, centering, and undo/redo history stay consistent across copy/paste and library insertion.
3. **Live Hand-Drawn Thumbnails via `ScenePainter`:**
   - `MiDrawLibraryPanel` renders thumbnails directly using `ScenePainter` inside a `RepaintBoundary` with `paintBackground: false` and `paintGrid: false`, fitted to `getCommonBounds`, avoiding duplicate preview rendering logic.
4. **Golden Parity Scope (`T3.18`):**
   - `test/arrow_frame_group_golden_test.dart` verifies arrow drawables (including elbow arrows), frame bounds/membership, and group common bounds against the `@excalidraw/excalidraw@0.18.1` oracle (`<= 1e-6 px`).
   - Multi-point linear elements remain excluded from envelope `bounds` comparison because Excalidraw expands them using Rough.js ops while their drawables themselves match strictly.

## Consequences

- `lib/src/core/` stays reusable and testable without Flutter.
- All M3 features compose cleanly with `T2.26`–`T2.27` delta history and undo/redo.
- Only `v0.4` sync (`onChange` deltas, `reconcile`, `applyRemoteChanges`, remote cursors) and `v1.0` hardening/embedded PNG+SVG scenes remain.
