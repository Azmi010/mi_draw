# Accessibility & Semantics Audit Checklist (`T5.03` / `NFR-05`)

- **Date:** 2026-12-28
- **Scope:** Public editor UI widgets (`MiDrawMobileToolbar`, `MiDrawZoomControls`, `MiDrawColorPanel`, `MiDrawStylePanel`, `MiDrawTextPanel`, `MiDrawLibraryPanel`, `MiDrawTextOverlay`)
- **Automated test:** `test/editor/accessibility_audit_test.dart`

## Internal Checklist

| Requirement | Status | Notes |
|---|---|---|
| Touch target `>= 44 dp` on primary toolbar buttons | PASS | `MiDrawMobileToolbar`, `MiDrawZoomControls`, `MiDrawColorPanel`, `MiDrawStylePanel`, `MiDrawTextPanel` all enforce `minWidth: 44, minHeight: 44`. |
| Touch target `>= 44 dp` on library panel header actions | PASS | Fixed `Import`, `Export`, and `Close` buttons from `36×36 dp` to `44×44 dp`. |
| Touch target on library tile corner remove button | EXCEPTION | Raised from `22×22 dp` to `32×32 dp` inside ~`79×79 dp` tiles; using `44×44 dp` would overlap the tile center and intercept insert taps. |
| Semantic labels on all icon/swatch/option buttons | PASS | All buttons expose descriptive labels and `button` / `selected` / `enabled` states. |
| No duplicated tooltip announcements in semantics tree | PASS | Added `excludeSemantics: true` on explicit `Semantics` wrappers across all editor buttons so tooltips don't duplicate screen-reader labels while remaining discoverable by `find.byTooltip`. |
| Separate semantics nodes for tile insert vs. remove | PASS | `MiDrawLibraryPanel` tile insert target and remove `IconButton` are now siblings inside `Stack` rather than nested under one `Semantics`. |
| Descriptive labels on custom hex controls | PASS | `SegmentedButton` segments now expose `Stroke hex` / `Background hex` (instead of `S` / `B`), and the `TextField` exposes `Stroke hex color` / `Background hex color`. |
| Inline text editor semantics | PASS | `MiDrawTextOverlay` wraps `EditableText` in `Semantics(label: 'Text editor', textField: true)`. |
| Slider semantics on opacity control | PASS | `MiDrawStylePanel` opacity `Slider` exposes `slider: true`, `label: 'Opacity'`, and current percentage/`Mixed` value. |
| Toolbar & panel contrast (light & dark themes) | PASS | All chrome uses Material 3 `ColorScheme` pairs (`onSurface`/`surface`, `onPrimaryContainer`/`primaryContainer`, `error`/`surface`, `onSurfaceVariant`/`surface`). |

## Fixes Applied During Audit

1. [mi_draw_library_panel.dart](../lib/src/editor/mi_draw_library_panel.dart) — raised header button constraints from `36×36` to `44×44`, raised tile remove button from `22×22` to `32×32`, split insert vs. remove semantics into sibling nodes with explicit `label` and `excludeSemantics: true`, and added `enabled: !disabled`.
2. [mi_draw_mobile_toolbar.dart](../lib/src/editor/mi_draw_mobile_toolbar.dart) — added `excludeSemantics: true` on `_ToolbarButton` `Semantics`.
3. [mi_draw_zoom_controls.dart](../lib/src/editor/mi_draw_zoom_controls.dart) — added `enabled: onPressed != null` and `excludeSemantics: true` on `_ZoomIconButton` and the zoom percentage button.
4. [mi_draw_color_panel.dart](../lib/src/editor/mi_draw_color_panel.dart) — added `excludeSemantics: true` on swatch `Semantics`, descriptive `Stroke hex` / `Background hex` labels on `SegmentedButton` segments, and dynamic `Semantics` label on the hex `TextField`.
5. [mi_draw_style_panel.dart](../lib/src/editor/mi_draw_style_panel.dart) — added `excludeSemantics: true` on `_StyleOptionButton` `Semantics`.
6. [mi_draw_text_panel.dart](../lib/src/editor/mi_draw_text_panel.dart) — verified `_TextOptionButton` already uses `excludeSemantics: true` on `Semantics`.
7. [text_editor_overlay.dart](../lib/src/editor/text_editor_overlay.dart) — wrapped `EditableText` in `Semantics(label: 'Text editor', textField: true)`.
