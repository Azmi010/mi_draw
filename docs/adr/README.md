# Architecture Decision Records (ADRs) — `mi_draw`

Daftar keputusan arsitektur yang sudah diverifikasi dan dikunci pada akhir **Fase 0 (`S0.0`–`S0.16`)**, sebelum masuk ke **M0 (Setup)** dan **M1 (`v0.1` Core & Viewer)**.

## Daftar ADR

| ADR | Judul | Status | Sumber Spike |
|---|---|---|---|
| [ADR-0001](0001-pure-dart-core-and-self-ported-generators.md) | Pure-Dart `core/`, Acuan Excalidraw `v0.18.1`, & Self-Port Generator Sketsa | Accepted | `S0.1`, `S0.4`, `S0.5`, `S0.6`, `S0.12` |
| [ADR-0002](0002-geometry-parity-tolerances-and-text-measurement.md) | Toleransi Kesamaan Geometri, Boundary Rounding SVG, & Strategi Pengukuran Teks | Accepted | `S0.4`–`S0.7`, `S0.12` |
| [ADR-0003](0003-bundled-fonts-and-licensing-policy.md) | Kebijakan Bundling Font Terverifikasi, Fallback, & Atribusi Lisensi | Accepted | `S0.8` |
| [ADR-0004](0004-lazy-shape-cache-and-viewport-culling.md) | Lazy Per-Element `Path` Cache, Viewport Culling, & Pemisahan Layer Render | Accepted | `S0.9` |
| [ADR-0005](0005-explicit-canvas-gesture-arena-and-text-overlay.md) | Explicit `OneSequenceGestureRecognizer` Arena & Sinkronisasi Overlay `EditableText` | Accepted | `S0.10`, `S0.11` |
| [ADR-0006](0006-sync-compatible-delta-history-and-schema-migration.md) | Property-Level Delta History Kompatibel Sinkronisasi & Kebijakan Migrasi `restore` | Accepted | `S0.13`, `S0.14` |
| [ADR-0007](0007-sdk-constraints-and-platform-renderer-support.md) | Constraint Minimum Flutter/Dart SDK & Dukungan Renderer Web/Platform | Accepted | `S0.15` |

## Keputusan Gate Fase 0 → M0 / M1 (`S0.16`)

**Keputusan:** **LANJUT (GO) ke M0 dan M1 (`v0.1`).**

**Ringkasan Kesiapan:**
- Seluruh 16 spike (`S0.0`–`S0.15`) selesai tanpa blocker arsitektur.
- Paritas geometri inti terverifikasi terhadap oracle Chrome `@excalidraw/excalidraw@0.18.1` (`roughjs` line/curve `maxDiff = 0.0`, fill patterns `<= 2.84e-14`, `perfect-freehand` `<= 2.84e-14`, `RoughRandom` `.toSigned(32)` `maxDiff = 0` di Dart VM / `dart2js` / `dart2wasm`, `binding`/`elbow` `118/118`, `restore` `3,072/3,072`, `history` `100/100`).
- Risiko lisensi font dan kegagalan `.woff2` di Android terselesaikan (3 TTF terverifikasi ~`422.6 KB`).
- Target performa `NFR-01` (60 fps / `<300 ms` open) tervalidasi di iOS, Chrome Web (CanvasKit & SkWasm), dan perangkat Android entry-level (`SM A135F`) dengan strategi lazy cache + culling.
