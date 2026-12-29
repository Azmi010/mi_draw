# Public API Reference (`mi_draw` v1.0 Freeze)

- Status: **Frozen for v1.0** (`T5.06`)
- Date: 2026-12-29
- Reference Excalidraw version: `@excalidraw/excalidraw@0.18.1` (document & library schema `v2`)
- Minimum SDK: `Dart ^3.14.0`, `Flutter >=3.50.0`

## Entry Points

`package:mi_draw/mi_draw.dart` re-exports the entire public API from all three
architectural layers:

| Entry point | Role |
|---|---|
| `package:mi_draw/mi_draw.dart` | Main barrel library (re-exports `editor.dart`, `render.dart`, and `src/core/core.dart`). |
| `package:mi_draw/render.dart` | Flutter renderers, caches, font loader, SVG/PNG exporters, `MiDrawViewer`, and `MiDrawController`. |
| `package:mi_draw/editor.dart` | `MiDrawCanvas`, `MiDrawConfig`, gesture arena, text overlay, UI tokens, and built-in toolbars/panels. |
| `package:mi_draw/src/core/core.dart` | Pure-Dart core (no `package:flutter` or `dart:ui`): models, serialization, geometry, rough/freehand generators, hit-testing, history, and sync. |

## Core Public API Summary

### 1. Editor (`package:mi_draw/editor.dart`)

| Symbol | Summary |
|---|---|
| `MiDrawCanvas` / `MiDrawCanvasState` | Primary interactive editor widget (pan, zoom, drawing, selection, transforms, snapping, undo/redo, text overlay, collaborator cursors). |
| `MiDrawConfig` / `MiDrawTheme` | Configuration for `viewMode`, built-in toolbar/menu/zoom control visibility, `responsiveLayout`, alignment, padding, and theme (`light`, `dark`, `system`). |
| `MiDrawUiTokens` | Design tokens (surfaces, borders, dividers, accents, active states, shadows, typography, radii) for `light` and `dark`. |
| `MiDrawIsland`, `MiDrawSectionHeader`, `MiDrawOverlayDivider` | Base floating-island UI primitives shared by the built-in toolbar and panels. |
| `MiDrawMobileToolbar` | Adaptive toolbar (floating top-center on desktop/tablet with optional shortcut badges; compact bottom bar on mobile). |
| `MiDrawStylePanel` | Element property inspector (fill style, stroke width/style, sloppiness/roughness, edges/roundness, opacity). |
| `MiDrawColorPanel` | Stroke and fill color panel with presets and custom hex input. |
| `MiDrawTextPanel`, `VerifiedExcalidrawFont` | Text property panel (verified bundled fonts, font size, alignment). |
| `MiDrawZoomControls` | Floating undo/redo and zoom pill (`zoomIn`, `zoomOut`, `resetZoom`). |
| `MiDrawMenuButton`, `MiDrawExportFormat` | Floating menu button (Grid, Theme, Fit/Reset, Paste, Library, Open, Export). |
| `MiDrawLibraryPanel`, `MiDrawLibraryItemInsertedCallback` | `.excalidrawlib` library panel with thumbnail previews, import/export actions, and canvas insertion. |
| `MiDrawGestureSurface`, `MiDrawGestureRecognizer`, `CanvasGestureConfig`, `CanvasGestureCallbacks`, `CanvasGestureSample`, `CanvasInteractionPhase` | Explicit gesture arena for touch, stylus, mouse, trackpad, and pinch-zoom. |
| `MiDrawTextOverlay` / `MiDrawTextOverlayState` | `EditableText` overlay synchronized with position, zoom, rotation, and IME. |
| `ElbowSegmentOverlay` | Manual segment drag-handle overlay for elbow arrows. |

### 2. Render & Controller (`package:mi_draw/render.dart`)

| Symbol | Summary |
|---|---|
| `MiDrawController` | Primary `ChangeNotifier` managing the scene, editor state, selection, viewport, delta history, undo/redo, sync (`onChange`, `applyRemoteChange`, `applyRemoteChanges`, `beginLocalEdit`, `endLocalEdit`), clipboard, library, frames, groups, z-order, align/distribute, lock/link, and exports. |
| `MiDrawPickedImage`, `MiDrawImagePicker` | External image-picker callback contract for inserting images into `files`. |
| `MiDrawViewer`, `MiDrawViewerController` | Lightweight read-only viewer widget with pan, zoom, and `fitToContent`. |
| `ScenePainter`, `ShapePainter`, `LinearPainter`, `FreeDrawPainter`, `ExcalidrawTextPainter`, `ExcalidrawImagePainter`, `CollaboratorOverlayPainter` | `CustomPainter` implementations per layer and element type. |
| `ShapeCache`, `CachedDrawableEntry`, `SceneRenderIndex` | Lazy LRU `Path` cache keyed by `(id, version, seed)` and spatial index for viewport culling. |
| `DecodedImageCache` | Cache for decoded image `dataURL` payloads. |
| `svg_exporter.dart` / `png_exporter.dart` / `path_conversion.dart` / `excalidraw_font.dart` | SVG/PNG export (including scene embedding), drawable-to-`ui.Path` conversion, and loader/fallback for the 3 bundled TTF fonts. |

### 3. Pure-Dart Core (`package:mi_draw/src/core/core.dart`)

| Area | Key Symbols |
|---|---|
| Model & Scene | `Scene`, `AppState`, `ExcalidrawTheme`, `BinaryFiles`, `BinaryFileData`, `EditorState`, `EditorStyleState`, `MiDrawTool`, `Point2D` |
| Elements | `ExcalidrawElement`, `ExcalidrawElementBaseData`, `RawExcalidrawElement`, `ExcalidrawRectangleElement`, `ExcalidrawEllipseElement`, `ExcalidrawDiamondElement`, `ExcalidrawLinearElement`, `ExcalidrawLineElement`, `ExcalidrawArrowElement`, `ExcalidrawFreedrawElement`, `ExcalidrawTextElement`, `ExcalidrawImageElement`, `ExcalidrawFrameElement`, `ExcalidrawOpaqueElement` |
| Enums & Value Objects | `ExcalidrawElementType`, `FillStyle`, `StrokeStyle`, `Roundness`, `RoundnessType`, `BoundElement`, `BoundElementType`, `Arrowhead`, `TextAlign`, `VerticalAlign`, `ImageStatus`, `ImageCrop`, `PointBinding`, `FixedSegment` |
| Serialization | `SceneRestore`, `ExcalidrawClipboardData`, `ExcalidrawLibrary`, `ExcalidrawLibraryItem`, `LibraryItemStatus`, `scene_embed.dart`, `zlib_codec.dart` |
| Geometry & Layout | `Bounds`, `ElementAbsoluteCoords`, `SceneViewport`, `SpatialIndex`, `CubicBezier`, `LineSegment`, `Matrix2D`, `Vector2D`, `Point2DMath`, `ElementAlignment`, `ElementDistribution`, `SnapGuide`, `PointSnapGuide`, `GapSnapGuide`, `SnapOrientation`, `SnapResult` |
| Hit-Testing & Interaction | `MarqueeSelectionMode`, `TransformHandleType`, `TransformHandlesLayout`, `ShapeDrawingSession`, `FrameDrawingSession`, `LinearDrawingSession`, `LinearPointerUpResult`, `FreedrawDrawingSession` |
| Rough & Freehand | `RoughGenerator`, `RoughRandom`, `RoughOptions`, `Drawable`, `OpSet`, `Op`, `OpType`, `OpSetType`, `HachureLine`, `SvgPathSegment`, `FreehandOptions`, `FreehandInputPoint`, `FreehandTaperOptions`, `StrokePoint` |
| Arrow, Binding, Z-Order | `LinearRoutingMode`, `ElbowSegmentHandle`, `BinaryHeap`, `BindingHeading`, `ArrowBindingCommitResult`, `ZOrderAction`, `ZOrderResult`, `fractional_index.dart` |
| History & Sync | `Store`, `StoreSnapshot`, `StoreIncrement`, `History`, `HistoryEntry`, `HistoryResult`, `ElementsChange`, `AppStateChange`, `ObservedAppState`, `PropDelta`, `CaptureUpdateAction`, `MiDrawChange`, `MiDrawElementDelta`, `MiDrawElementDeltaOp`, `MiDrawChangeSource`, `MiDrawChangeCallback`, `MiDrawChangeThrottler`, `MiDrawCollaborator` |

## Breaking Changes & Deprecations for v1.0

### Removed
- `class Calculator` (leftover `flutter create --template=package` template) in `lib/mi_draw.dart`.

### Deprecated
- No other public `mi_draw` APIs are marked `@Deprecated` at the `v1.0` freeze. All exports in `lib/mi_draw.dart`, `lib/render.dart`, `lib/editor.dart`, and `lib/src/core/core.dart` are stable and follow strict semver starting at `1.0.0`.

## Stability Notes

- Breaking changes to any symbol listed above may only occur in the next major version (`2.0.0+`).
- Files under `lib/src/**` that are **not** re-exported by a public barrel are internal implementation details and may change in minor/patch releases.
- `.excalidraw` and `.excalidrawlib` schema compatibility targets `@excalidraw/excalidraw@0.18.1` (`v2`). Unknown properties and element types are preserved opaquely on round-trip.
