# View-Only Mode (`T4.08`, `FR-12`)

`mi_draw` supports a first-class read-only **view mode** designed for embedded
previews, review workflows, and read-only collaborative participants receiving
live remote updates.

## Enabling View-Only Mode

### Declarative (via `MiDrawConfig`)

```dart
MiDrawCanvas(
  controller: controller,
  config: const MiDrawConfig(
    viewMode: true,
    showToolbar: false,
    showZoomControls: true,
    theme: MiDrawTheme.system,
  ),
)
```

When `MiDrawConfig.viewMode` changes, `MiDrawCanvas` automatically syncs the
flag to `controller.setViewMode(enabled: config.viewMode)`.

### Imperative (via `MiDrawController`)

```dart
controller.setViewMode(enabled: true);
final isReadOnly = controller.viewModeEnabled;
```

## Behavior Contract

### Allowed in view-only mode
- **Pan, zoom, pinch, and `fitToContent`** (via touch, trackpad, mouse wheel,
  `MiDrawZoomControls`, and view keyboard shortcuts such as `Ctrl/Cmd + =/- /0`
  and `Shift+1`).
- **Reading and exporting** (`scene`, `toJson()`, `exportSvg()`, `exportPng()`).
- **Applying remote sync changes** (`applyRemoteChange()` /
  `applyRemoteElements()`), so read-only peers stay up to date in real time.

### Blocked / cleared in view-only mode
- Enabling view mode immediately clears `selectedElementIds`,
  `selectedGroupIds`, `editingGroupId`, and `editingElementId`, and switches
  away from drawing/eraser tools to `MiDrawTool.hand`.
- Active in-progress drawing sessions on `MiDrawCanvas` are cancelled.
- `setTool(...)` ignores drawing tools and `MiDrawTool.eraser`.
- Undo/redo (`canUndo` and `canRedo` return `false`; `undo()` / `redo()` return
  `false`).
- Grouping, ungrouping, alignment, distribution (`canGroupSelection`,
  `canUngroupSelection`, `canAlignSelection`, `canDistributeSelection` return
  `false`), editing shortcuts (`Delete`, `Backspace`, `Ctrl/Cmd+A/C/X/V/D/Z/Y`,
  drawing tool keys), and style/color/text/library mutations in the built-in
  panels are disabled.
- Built-in `MiDrawMobileToolbar` disables drawing/eraser/edit actions while
  keeping navigation tools usable.
