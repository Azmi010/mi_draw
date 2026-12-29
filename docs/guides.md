# Guides, Integration Recipes, and FAQ

Practical integration patterns for `mi_draw` (`v1.0`, compatible with
`@excalidraw/excalidraw@0.18.1`, schema & library `v2`).

For the full frozen symbol catalog, see [api-reference.md](./api-reference.md).

---

## Integration Recipes

### 1. Full Interactive Editor with Built-in Excalidraw-Style UI

Enable `showToolbar`, `showZoomControls`, `showMenu`, and `responsiveLayout` on
`MiDrawConfig` to get the adaptive floating-island UI (top-center toolbar on
tablet/desktop, compact bottom bar on mobile, light/dark tokens via
`MiDrawUiTokens`).

```dart
import 'package:flutter/material.dart';
import 'package:mi_draw/mi_draw.dart';

class WhiteboardPage extends StatefulWidget {
  const WhiteboardPage({super.key});

  @override
  State<WhiteboardPage> createState() => _WhiteboardPageState();
}

class _WhiteboardPageState extends State<WhiteboardPage> {
  final MiDrawController _controller = MiDrawController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: MiDrawCanvas(
        controller: _controller,
        autofocus: true,
        config: const MiDrawConfig(
          showToolbar: true,
          showZoomControls: true,
          showMenu: true,
          responsiveLayout: true,
          theme: MiDrawTheme.system,
        ),
        onOpenFile: () {
          // Load a .excalidraw / .svg / .png file into _controller.
        },
        onExport: (format) async {
          switch (format) {
            case MiDrawExportFormat.png:
              await _controller.exportPng(scale: 2, embedScene: true);
            case MiDrawExportFormat.svg:
              _controller.exportSvg(embedScene: true);
            case MiDrawExportFormat.json:
              _controller.toJson(pretty: true);
          }
        },
      ),
    );
  }
}
```

### 2. Read-Only Viewer vs. `viewMode`

Use `MiDrawViewer` when you only need lightweight display, pan, zoom, and
`fitToContent`. Use `MiDrawCanvas` with `MiDrawConfig(viewMode: true)` when you
want link opening, remote collaborator cursors, or live toggling between view
and edit modes. See [view-mode.md](./view-mode.md) for the full contract.

### 3. Export & Import Embedded Scene in PNG / SVG

`mi_draw` supports Excalidraw-compatible embedded scene payloads inside PNG
(`tEXt`/`iTXt` chunk) and SVG (`<!-- payload-start -->` metadata comment):

```dart
// Export with embedded scene data
final svg = controller.exportSvg(background: true, padding: 16, embedScene: true);
final pngBytes = await controller.exportPng(
  scale: 2,
  background: true,
  padding: 16,
  embedScene: true,
);

// Re-import into a fresh controller
controller.loadFromSvg(svg);
controller.loadFromPng(pngBytes);
```

### 4. Custom Image Picker

Supply `onPickImage` to `MiDrawCanvas` so the Image tool can pull bytes from
`file_picker`, `image_picker`, or any custom source:

```dart
MiDrawCanvas(
  controller: controller,
  onPickImage: () async {
    final picked = await yourPicker.pickImage();
    if (picked == null) return null;
    return MiDrawPickedImage(
      mimeType: picked.mimeType,
      bytes: picked.bytes,
    );
  },
)
```

### 5. Library (`.excalidrawlib`) Integration

Load, save, and export Excalidraw v1/v2 libraries through `MiDrawController` and
render them with `MiDrawLibraryPanel`:

```dart
controller.loadLibraryFromJson(excalidrawLibJson);
final exportedLib = controller.exportLibraryToJson();
```

### 6. Real-Time Sync & Remote Collaborators

Connect any transport (WebSocket, WebRTC, Firestore, etc.) by forwarding
serialized `MiDrawChange` deltas and passing remote `MiDrawCollaborator`
presence to `MiDrawCanvas`:

```dart
final controller = MiDrawController(
  onChangeThrottle: const Duration(milliseconds: 50),
  onChange: (change) {
    transport.send(change.toJson());
  },
);

// When receiving a remote message:
transport.onMessage((json) {
  controller.applyRemoteChange(MiDrawChange.fromJson(json));
});
```

- Wire specification: [sync-delta-spec.md](./sync-delta-spec.md)
- Serverless dual-canvas demo: [local_sync_demo.dart](../example/lib/local_sync_demo.dart)

### 7. Pure-Dart Core Usage (No Flutter Dependency)

To inspect, migrate, or transform `.excalidraw` documents in a Dart CLI,
server, or isolate, import `package:mi_draw/src/core/core.dart` directly. It
never imports `package:flutter` or `dart:ui`:

```dart
import 'package:mi_draw/src/core/core.dart';

final scene = Scene.fromJsonString(rawJson);
final normalized = SceneRestore.restore(scene);
final roundTripped = normalized.toJsonString(pretty: true);
```

---

## Frequently Asked Questions (FAQ)

### Why do Excalidraw drawings using `Excalifont` or `Virgil` look slightly different?
Only 3 unmodified upstream `.ttf` fonts are bundled (`Nunito` w500,
`Lilita One`, and `Comic Shanns Mono`, ~422.6 KB total). `Excalifont` and
`Virgil` are distributed upstream as `.woff2`-only, which fails silently in
Android Skia/Minikin, and converting `.woff2` files with Reserved Font Names is
prohibited by our font licensing policy. Unbundled fonts fall back to system
fonts while preserving the original `fontFamily` and stored `width`/`height`
for safe round-tripping.

### Are unknown properties or future Excalidraw element types lost on save?
No. Unknown fields are kept in each element's raw metadata map, and unsupported
element types (`embeddable`, `iframe`, `magicframe`, and future types) are
preserved opaquely as `ExcalidrawOpaqueElement` during load/save round-trips.

### Does `mi_draw` require a WebView or JavaScript runtime?
No. Everything is implemented in pure Dart and rendered natively via Flutter
`CustomPainter`.

### Which Web renderers are supported?
**CanvasKit (`dart2js`)** and **SkWasm (`dart2wasm`, with automatic CanvasKit
fallback)**. The legacy HTML renderer was removed in Flutter `3.50.0` and is
not supported. `COOP`/`COEP` headers are **not** required.

### Is `mi_draw` affiliated with Excalidraw?
No. `mi_draw` is an independent MIT-licensed Flutter package compatible with the
Excalidraw file format.

### How is performance handled for large scenes (500–2,000+ elements)?
`ScenePainter` uses lazy per-element `ShapeCache` (LRU, keyed by
`(id, version, seed)`), `SpatialIndex` + `SceneRenderIndex` caching, viewport
culling, and a `RepaintBoundary`-isolated static layer.

### Why are `oracle` tests skipped in CI?
Generated Excalidraw oracle outputs live in `test/fixtures/oracle/`, which is
gitignored. Tests that read those files check `existsSync()` and call
`markTestSkipped(...)` when absent. To run them locally, run
`dart run tool/regenerate_oracle.dart` (requires Node.js & Chromium).
