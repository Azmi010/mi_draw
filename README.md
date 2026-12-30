# mi_draw

A native Flutter hand-drawn canvas package compatible with the Excalidraw file
format (`.excalidraw` v2), written in pure Dart and rendered with
`CustomPainter` — no WebView or JavaScript bundle required.

> **Disclaimer:** `mi_draw` is an independent open-source project compatible
> with the Excalidraw format. It is **not** affiliated with, endorsed by, or
> sponsored by Excalidraw.

> **Status:** **v1.0 (Stable API)** — read/write `.excalidraw` v2 &
> `.excalidrawlib`, embedded scene PNG/SVG round-trip, deterministic rough &
> freehand geometry (`<= 2.84e-14 px` observed parity), responsive
> Excalidraw-style floating UI (`MiDrawUiTokens`), bound/elbow arrows, groups,
> frames, snapping, eraser, library panel, `SpatialIndex` viewport culling for
> 2,000+ elements, versioned sync deltas with deterministic reconciliation,
> view-only mode, and remote collaborator cursor/laser overlays.

## Screenshots

| Desktop / Web | Mobile |
| :---: | :---: |
| ![mi_draw web example](https://raw.githubusercontent.com/Azmi010/mi_draw/main/docs/images/web.png) | <img src="https://raw.githubusercontent.com/Azmi010/mi_draw/main/docs/images/mobile.png" alt="mi_draw mobile example" width="260" /> |

## Quick Start

```dart
import 'package:flutter/material.dart';
import 'package:mi_draw/mi_draw.dart';

class ViewerPage extends StatefulWidget {
  const ViewerPage({super.key, required this.excalidrawJson});

  final String excalidrawJson;

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> {
  late final MiDrawController _controller;

  @override
  void initState() {
    super.initState();
    _controller = MiDrawController()..loadFromJson(widget.excalidrawJson);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            icon: const Icon(Icons.fit_screen),
            onPressed: _controller.fitToContent,
          ),
        ],
      ),
      body: MiDrawViewer(
        scene: _controller.scene,
        controller: _controller.viewportController,
        shapeCache: _controller.shapeCache,
        imageCache: _controller.imageCache,
      ),
    );
  }
}
```

You can also export scenes directly from `MiDrawController`:

```dart
final json = _controller.toJson();
final svg = _controller.exportSvg(embedScene: true);
final pngBytes = await _controller.exportPng(
  scale: 2,
  background: true,
  embedScene: true,
);
```

### Editor Configuration & Theme

Use `MiDrawCanvas` with `MiDrawConfig` to configure view-only mode, responsive
built-in floating UI overlays (`showToolbar`, `showZoomControls`, `showMenu`),
and color theme (`MiDrawTheme.light`, `MiDrawTheme.dark`, or
`MiDrawTheme.system`):

```dart
MiDrawCanvas(
  controller: _controller,
  config: const MiDrawConfig(
    viewMode: false,
    showToolbar: true,
    showZoomControls: true,
    showMenu: true,
    responsiveLayout: true,
    theme: MiDrawTheme.system,
  ),
)
```

For full read-only behavior, allowed navigation/sync operations, and blocked
mutations when `viewMode: true`, see [docs/view-mode.md](docs/view-mode.md).

## Documentation

- **Frozen Public API (v1.0):** [docs/api-reference.md](docs/api-reference.md)
- **Guides, Recipes & FAQ:** [docs/guides.md](docs/guides.md)
- **Real-Time Sync Delta Spec:** [docs/sync-delta-spec.md](docs/sync-delta-spec.md)
- **View-Only Mode Contract:** [docs/view-mode.md](docs/view-mode.md)
- **Geometry Parity Report:** [docs/geometry-parity-report.md](docs/geometry-parity-report.md)
- **Accessibility Checklist:** [docs/accessibility-checklist.md](docs/accessibility-checklist.md)
- **Contributing Guide:** [CONTRIBUTING.md](CONTRIBUTING.md)
- **Release Checklist:** [docs/RELEASING.md](docs/RELEASING.md)
- **Architecture Decision Records (ADRs):** [docs/adr/README.md](docs/adr/README.md)

## Architecture

- `lib/src/core/`: Pure Dart models, JSON serialization/restoration, geometry,
  seeded rough & freehand stroke generation (strictly isolated from
  `package:flutter` and `dart:ui`).
- `lib/src/render/`: `CustomPainter` layers with lazy per-element `ShapeCache`,
  viewport culling, `MiDrawViewer`, `MiDrawController`, and PNG/SVG export.
- `lib/src/editor/`: Interactive editor (`MiDrawCanvas`, `MiDrawConfig`,
  `MiDrawTheme`, `MiDrawUiTokens`, `MiDrawMobileToolbar`, `MiDrawStylePanel`,
  `MiDrawColorPanel`, `MiDrawTextPanel`, `MiDrawLibraryPanel`,
  `MiDrawMenuButton`, `MiDrawZoomControls`, `MiDrawTextOverlay`,
  `ElbowSegmentOverlay`, and explicit gesture arena).

### Desktop Keyboard Shortcuts

`MiDrawCanvas` supports standard desktop shortcuts when not editing text:
- **Tools:** `V`/`1` (selection), `H` (hand), `R`/`2` (rectangle), `D`/`3` (diamond), `O`/`4` (ellipse), `A`/`5` (arrow), `L`/`6` (line), `P`/`7` (freedraw), `T`/`8` (text), `9` (image), `Q` (tool lock).
- **Edit & Selection:** `Ctrl/Cmd+Z` (undo), `Ctrl/Cmd+Shift+Z` / `Ctrl/Cmd+Y` (redo), `Ctrl/Cmd+A` (select all), `Ctrl/Cmd+C`/`X`/`V`/`D`, `Delete`/`Backspace`, `Arrow` nudge (`1` / `Shift+Arrow` `10`), `Enter` (edit selected text), `Escape` (cancel / deselect).
- **View:** `Ctrl/Cmd + =/- /0` (zoom in/out/reset), `Shift+1` (fit to content).

## Requirements & Platform Support

- **Dart:** `^3.14.0`
- **Flutter:** `>=3.50.0`
- **Primary platforms:** Android, iOS, Web (**CanvasKit** and **SkWasm**; the
  legacy HTML renderer is not supported). Works without requiring `COOP`/`COEP`
  server headers (optional `COOP`/`COEP` enables multi-threaded SkWasm).
- **Desktop (`macOS`, `Windows`, `Linux`):** Best-effort support.

## Real-Time Sync Integration (v0.4)

`mi_draw` does not bundle a backend server. Instead, it exposes a
transport-agnostic delta protocol (`mi_draw/delta`), deterministic pure-Dart
reconciliation, and external collaborator overlay support:

- **Wire format spec:** [docs/sync-delta-spec.md](docs/sync-delta-spec.md)
- **View-only viewer mode:** [docs/view-mode.md](docs/view-mode.md)
- **Serverless two-canvas example:** [example/lib/local_sync_demo.dart](example/lib/local_sync_demo.dart)

```dart
final controllerA = MiDrawController(
  onChange: (change) {
    final wire = MiDrawChange.fromJson(change.toJson());
    controllerB.applyRemoteChange(wire);
  },
);
```

To display remote participant cursors and laser trails, pass
`List<MiDrawCollaborator>` to `MiDrawCanvas(collaborators: ...)`.

## Format Compatibility & Known Limitations (v1.0)

- **Reference schema:** `@excalidraw/excalidraw@0.18.1` (`version: 2`,
  `VERSIONS.excalidraw = 2`, `VERSIONS.excalidrawLibrary = 2`). Unknown
  properties and unsupported element types (`embeddable`, `iframe`,
  `magicframe`, and future types) are preserved opaquely on load/save
  round-trip and are intentionally not rendered.
- **Bundled fonts:** `Nunito` (`fontFamily: 6`, weight `500`), `Lilita One`
  (`fontFamily: 7`), and `Comic Shanns Mono` (`fontFamily: 8`) are bundled as
  unmodified upstream `.ttf` assets (~422.6 KB total).
- **Unbundled fonts & text metrics:** `Excalifont` (`5`, Excalidraw's default
  `.woff2`-only font), `Virgil` (`1`), `Helvetica` (`2`), `Cascadia` (`3`),
  `Xiaolai SC` (`100`, 21.2 MB CJK), and system Emoji are **not** bundled. Text
  using these fonts renders with fallback/system fonts while preserving the
  original `fontFamily` and stored `width`/`height` on round-trip.
  - Because browser and Skia font rasterizers differ, pixel-identical text
    rendering is not a goal.
  - Text with `autoResize: true` is laid out without forced mid-line wrapping or
    tight box clipping so fallback fonts wider than `Excalifont` do not wrap or
    clip unexpectedly.
- **Known geometry parity notes:** Observed max error across the 36-file
  corpus is `2.842e-14 px` against the `1e-6 px` tolerance (see
  [docs/geometry-parity-report.md](docs/geometry-parity-report.md)). Linear
  element `getElementBounds` uses `points` directly rather than Rough.js
  curve/arrowhead ops.

## License

Licensed under the [MIT License](https://github.com/Azmi010/mi_draw/blob/main/LICENSE).
See [NOTICE](https://github.com/Azmi010/mi_draw/blob/main/NOTICE) and
[THIRD_PARTY_LICENSES](https://github.com/Azmi010/mi_draw/blob/main/THIRD_PARTY_LICENSES)
for attributions of ported algorithms and bundled fonts.
