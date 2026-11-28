# mi_draw

A native Flutter hand-drawn canvas package compatible with the Excalidraw file
format (`.excalidraw` v2), written in pure Dart and rendered with
`CustomPainter` — no WebView or JavaScript bundle required.

> **Disclaimer:** `mi_draw` is an independent open-source project compatible
> with the Excalidraw format. It is **not** affiliated with, endorsed by, or
> sponsored by Excalidraw.

> **Status:** Early development (M0/M1). Core models, renderer, and editor APIs
> are being built incrementally according to [PRD.md](./PRD.md) and
> [TASKS.md](./TASKS.md).

## Architecture

- `lib/src/core/`: Pure Dart models, JSON serialization/restoration, geometry,
  seeded rough & freehand stroke generation, hit-testing, reconciliation, and
  delta history (strictly isolated from `package:flutter` and `dart:ui`).
- `lib/src/render/`: `CustomPainter` layers with lazy per-element `ShapeCache`,
  viewport culling, and PNG/SVG export.
- `lib/src/editor/`: Gesture arena, drawing/transform tools, text overlay
  editor, toolbar, and property panels.

## Requirements & Platform Support

- **Dart:** `^3.14.0`
- **Flutter:** `>=3.50.0`
- **Primary platforms:** Android, iOS, Web (**CanvasKit** and **SkWasm**; the
  legacy HTML renderer is not supported). Works without requiring `COOP`/`COEP`
  server headers (optional `COOP`/`COEP` enables multi-threaded SkWasm).
- **Desktop (`macOS`, `Windows`, `Linux`):** Best-effort support.

## Format & Font Notes

- **Reference schema:** `@excalidraw/excalidraw@0.18.1` (`version: 2`). Unknown
  properties and unsupported element types (`embeddable`, `iframe`,
  `magicframe`) are preserved opaquely on load/save round-trip.
- **Bundled fonts:** `Nunito`, `Lilita One`, and `Comic Shanns Mono` (unmodified
  upstream `.ttf` assets). `Excalifont` and `Virgil` (`.woff2`-only upstream)
  and `Xiaolai SC` (21.2 MB CJK) are not bundled; stored element `width`/`height`
  and `fontFamily` IDs are preserved on round-trip, with fallback rendering.

## License

Licensed under the [MIT License](./LICENSE). See [NOTICE](./NOTICE) and
[THIRD_PARTY_LICENSES](./THIRD_PARTY_LICENSES) for attributions of ported
algorithms and bundled fonts.
