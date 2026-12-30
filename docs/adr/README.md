# Architecture Decision Records (ADRs) — `mi_draw`

Architectural decisions verified and locked at the end of **Phase 0 (`S0.0`–`S0.16`)**, prior to **M0 (Setup)** and **M1 (`v0.1` Core & Viewer)**.

## ADR Index

| ADR | Title | Status | Spike Source |
|---|---|---|---|
| [ADR-0001](0001-pure-dart-core-and-self-ported-generators.md) | Pure-Dart `core/`, Excalidraw `v0.18.1` Reference, & Self-Ported Sketch Generators | Accepted | `S0.1`, `S0.4`, `S0.5`, `S0.6`, `S0.12` |
| [ADR-0002](0002-geometry-parity-tolerances-and-text-measurement.md) | Geometry Parity Tolerances, SVG Rounding Boundary, & Text Measurement Strategy | Accepted | `S0.4`–`S0.7`, `S0.12` |
| [ADR-0003](0003-bundled-fonts-and-licensing-policy.md) | Verified Font Bundling Policy, Fallback, & License Attribution | Accepted | `S0.8` |
| [ADR-0004](0004-lazy-shape-cache-and-viewport-culling.md) | Lazy Per-Element `Path` Cache, Viewport Culling, & Render Layer Separation | Accepted | `S0.9` |
| [ADR-0005](0005-explicit-canvas-gesture-arena-and-text-overlay.md) | Explicit `OneSequenceGestureRecognizer` Arena & `EditableText` Overlay Sync | Accepted | `S0.10`, `S0.11` |
| [ADR-0006](0006-sync-compatible-delta-history-and-schema-migration.md) | Sync-Compatible Property-Level Delta History & `restore` Migration Policy | Accepted | `S0.13`, `S0.14` |
| [ADR-0007](0007-sdk-constraints-and-platform-renderer-support.md) | Minimum Flutter/Dart SDK Constraints & Web/Platform Renderer Support | Accepted | `S0.15` |
| [ADR-0008](0008-editor-cache-and-ui-architecture-m2.md) | M2 Editor Rendering Cache, Gesture-Grouped History, & Optional UI Overlay Config | Accepted | M2 (`T2.26`–`T2.33`) |
| [ADR-0009](0009-advanced-editor-arrows-structure-and-library.md) | M3 Advanced Editor — Arrows, Structure, Snapping, and Library | Accepted | M3 (`T3.01`–`T3.18`) |
| [ADR-0010](0010-sync-reconciliation-and-collaborator-overlay.md) | M4 Sync Reconciliation, Tie-Break Index Convergence, & Collaborator Overlay | Accepted | M4 (`T4.01`–`T4.12`) |
| [ADR-0011](0011-v1-stabilization-embed-spatial-index-and-ui-tokens.md) | v1.0 Stabilization — Embedded Scene Codec, Spatial Index, & `MiDrawUiTokens` | Accepted | M5 (`T5.01`–`T5.09`) |

## Phase 0 → M0 / M1 Gate Decision (`S0.16`)

**Decision:** **GO to M0 and M1 (`v0.1`).**

**Readiness Summary:**
- All 16 spikes (`S0.0`–`S0.15`) completed with no architectural blockers.
- Core geometry parity verified against the `@excalidraw/excalidraw@0.18.1` Chrome oracle (`roughjs` line/curve `maxDiff = 0.0`, fill patterns `<= 2.84e-14`, `perfect-freehand` `<= 2.84e-14`, `RoughRandom` `.toSigned(32)` `maxDiff = 0` on Dart VM / `dart2js` / `dart2wasm`, `binding`/`elbow` `118/118`, `restore` `3,072/3,072`, `history` `100/100`).
- Font licensing risks and Android `.woff2` decoding failure resolved (3 verified TTFs ~`422.6 KB`).
- `NFR-01` performance targets (60 fps / `<300 ms` open) validated on iOS, Chrome Web (CanvasKit & SkWasm), and an entry-level Android device (`SM A135F`) using lazy cache + viewport culling.
