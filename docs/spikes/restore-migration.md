# Spike S0.13: Legacy File Normalization & Schema Migration (`restore`)

- **Status:** Completed
- **Date:** 2026-11-27
- **Reference Version:** `@excalidraw/excalidraw@0.18.1` (`v0.18.1`, commit `a2ec2889`)
- **Goal:** Study Excalidraw's file normalization and legacy schema migration (`data/restore.ts`, `scene/normalize.ts`, `data/json.ts`, `data/url.ts`, `data/blob.ts`, `element/sizeHelpers.ts`, `element/linearElementEditor.ts`), verify every rule against Excalidraw `v0.18.1` and the 32-file corpus, and produce the mandatory case checklist for `T1.08`.

---

## 1. Upstream Architecture & `mi_draw` Boundary

| Upstream Source (`v0.18.1`) | LOC | Responsibility | Target in `mi_draw` |
|---|---:|---|---|
| `data/restore.ts` | 813 | `restore`, `restoreElements`, `restoreElement`, `restoreAppState`, `restoreLibraryItems`, `repairContainerElement` / `repairBoundElement` / `repairFrameMembership` | `lib/src/core/serialization/` |
| `scene/normalize.ts` | 15 | `getNormalizedZoom`, `getNormalizedGridSize`, `getNormalizedGridStep` | `lib/src/core/serialization/` |
| `element/sizeHelpers.ts` (L12–19, 203–231) | ~40 | `isInvisiblySmallElement`, `getNormalizedDimensions` | `lib/src/core/geometry/` |
| `element/linearElementEditor.ts` (L1110–1127) | ~18 | `getNormalizedPoints` (non-zero `points[0]` origin shift) | `lib/src/core/serialization/` + `core/arrow/` |
| `data/url.ts` | 36 | `normalizeLink` (trim, escape quotes, sanitize `javascript:`/`data:`/`vbscript:`) | `lib/src/core/serialization/` |

All normalization logic is pure Dart (`lib/src/core/`), free of `package:flutter` and `dart:ui`.

---

## 2. Mandatory Case Checklist for `T1.08`

### 2.1 Document-Level & Filtering Rules (`restoreElements`)
1. **Null / missing `elements`:** Treat `elements == null` as `[]` without throwing.
2. **Legacy `type == "selection"`:** Filter out completely (not kept in restored elements, without running `isInvisiblySmallElement`).
3. **Invisibly small elements (`isInvisiblySmallElement`):**
   - For `line`, `arrow`, `freedraw`: drop if `points` is a list with `points.length < 2` (see `25_legacy_non_zero_linear_origin.excalidraw` `single-pt-arrow`). *(Guard safely when `points` is missing/non-list — see Quirk #1 in Section 4.)*
   - For all other known element types: drop if `width == 0 && height == 0`.
4. **Duplicate element IDs:** Track seen `id`s across the restored array; if a duplicate `id` appears, assign a fresh random ID (`randomId()`).
5. **Missing/invalid fractional indices (`index`):** Run `syncInvalidIndices` so every restored element has a valid, monotonically ordered fractional `index` (and bump `version` when repaired).
6. **Unknown / future element types (`mi_draw` PRD Principle 2 & `T1.05` divergence):**
   - Upstream `v0.18.1` `restoreElement` drops unknown `type`s (`return null`).
   - Per `PRD.md` ("Jangan buang data yang tidak dikenal") and `T1.05`, `mi_draw` **must preserve unknown element types opaquely** as raw JSON maps/opaque models so round-trip save does not drop future Excalidraw element types.

### 2.2 Common Element Property Migrations (`restoreElementWithProperties`)
7. **Base defaults for missing fields:**
   - `version`: `element.version || 1` (never `0`)
   - `versionNonce`: `?? 0`, `index`: `?? null`, `isDeleted`: `?? false`, `id`: `|| randomId()`
   - `fillStyle`: `|| "solid"`, `strokeWidth`: `|| 2`, `strokeStyle`: `?? "solid"`, `roughness`: `?? 1`, `opacity`: `?? 100` (preserve `0`!)
   - `angle`: `|| 0`, `x`: `?? 0`, `y`: `?? 0`, `width`: `|| 0`, `height`: `|| 0`
   - `strokeColor`: `|| "#1e1e1e"`, `backgroundColor`: `|| "transparent"`, `seed`: `?? 1`
   - `groupIds`: `?? []`, `frameId`: `?? null`, `locked`: `?? false`, `updated`: `?? nowMs`
8. **Negative dimensions (`getNormalizedDimensions`):**
   - If `width < 0`: `x = x - width.abs()`, `width = width.abs()`.
   - If `height < 0`: `y = y - height.abs()`, `height = height.abs()`.
9. **Legacy `strokeSharpness` → `roundness` (v1 → v2, see `24_legacy_v1_stroke_sharpness.excalidraw`):**
   - If `roundness` is already non-null, keep it.
   - Else if `strokeSharpness == "round"`:
     - For `rectangle`, `embeddable`, `iframe`, `image` (`isUsingAdaptiveRadius`): set `{ "type": 1 }` (`ROUNDNESS.LEGACY`).
     - For `diamond`, `line`, `arrow`, etc.: set `{ "type": 2 }` (`ROUNDNESS.PROPORTIONAL_RADIUS`).
   - Else (`"sharp"` or absent): `roundness = null`.
10. **Legacy `boundElementIds` → `boundElements`:**
    - If `boundElementIds` is present (`string[]`), convert to `boundElementIds.map((id) => { "type": "arrow", "id": id })`; otherwise `boundElements ?? []`.
11. **URL sanitization (`link`):**
    - If `link` is non-null, trim whitespace, escape `"`, and replace dangerous schemes (`javascript:`, `data:`, `vbscript:`) with `"about:blank"`.
12. **Unknown property preservation (`...element` spread):**
    - Preserve any unrecognized top-level keys on elements (e.g. host custom fields) and `customData` across load/save.

### 2.3 Per-Type Migrations (`restoreElement`)
13. **Legacy `"draw"` type → `"line"` (`restore.ts:298`):**
    - Convert `type: "draw"` to `type: "line"`, defaulting `startArrowhead: null`, `endArrowhead: null`.
14. **Linear (`line`, `draw`, `arrow`) point & origin normalization (`25_legacy_non_zero_linear_origin.excalidraw`):**
    - If `points` is not an array or `points.length < 2`, synthesize `[[0, 0], [width, height]]`.
    - If `points[0] != [0, 0]`: shift `x += points[0][0]`, `y += points[0][1]` and subtract `points[0]` from every point (`LinearElementEditor.getNormalizedPoints`).
    - Recompute `width` & `height` via `getSizeFromPoints(points)` (`max(x) - min(x)`, `max(y) - min(y)`).
    - Reset `lastCommittedPoint = null`.
15. **Arrow defaults & elbow fields:**
    - `startArrowhead`: `?? null`; `endArrowhead`: default `"arrow"` **only when `endArrowhead` key is `undefined`** (preserve explicit `null`!).
    - `repairBinding` on `startBinding`/`endBinding`: default `focus = binding.focus || 0`; if `elbowed == true`, require `fixedPoint` (otherwise drop binding to `null`) and apply `normalizeFixedPoint` (`0.5 ± 1e-4 → 0.5001`).
    - For `elbowed == true`, preserve `fixedSegments`, `startIsSpecial`, `endIsSpecial`.
16. **Text element migrations:**
    - Remove legacy Obsidian `rawText` attribute (`delete element.rawText`). *(Note: per PRD Principle 2, decide explicitly if `mi_draw` strips `rawText` like upstream or keeps it in unknown bag — stripping matches `v0.18.1` `restore.ts:234` to prevent Obsidian conflicts.)*
    - Legacy `"font": "<px> <FontName>"` (e.g. `"20px Virgil"`): parse `fontSize = parseFloat(...)`, map `fontFamily` via `FONT_FAMILY[name]` with fallback to `DEFAULT_FONT_FAMILY = 5` (`Excalifont`).
    - `textAlign`: `|| "left"`, `verticalAlign`: `|| "top"`, `containerId`: `?? null`, `autoResize`: `?? true`, `originalText`: `|| text`.
    - `lineHeight`: if missing/`0`: if `height != 0`, compute `detectLineHeight(text, height, fontSize)` (`height / lineCount / fontSize`); else use per-font default (`Excalifont: 1.25`, `Nunito: 1.35`, `Lilita One: 1.15`, `Comic Shanns: 1.25`, `Virgil: 1.25`, `Helvetica: 1.15`, `Cascadia: 1.2`, `Liberation Sans: 1.15`). *(See Quirk #2 in Section 4 for `fontSize` ordering!)*
    - Empty text (`text == ""` while `!isDeleted`): set `originalText = ""`, `isDeleted = true`, and `bumpVersion`.
17. **Freedraw, Image, Frame:**
    - `freedraw`: preserve `points`, `simulatePressure`, `pressures`; reset `lastCommittedPoint = null`.
    - `image`: `status: || "pending"`, `fileId`, `scale: || [1, 1]`, `crop: ?? null`.
    - `frame` / `magicframe`: `name: ?? null`.

### 2.4 Post-Restore Structural & Binding Repairs (`repairBindings: true`)
18. **Dangling `frameId`:** Set `frameId = null` if referenced frame element does not exist in restored map.
19. **Container ↔ Bound Text consistency:**
    - If text has `containerId` pointing to missing element → set `containerId = null`.
    - If text is non-deleted and container's `boundElements` lacks `{ type: "text", id }` → append it (`repairBoundElement`).
    - On containers with `boundElements`: deduplicate IDs, drop entries pointing to missing or `isDeleted: true` elements, and backfill `boundText.containerId = container.id` if missing (`repairContainerElement`).
20. **Dangling linear bindings:** Clear `startBinding` / `endBinding` to `null` if target `elementId` is missing or if element is not an `arrow`.
21. **Broken / extreme elbow arrows (for `T3.04` integration):**
    - Unbound elbow arrow failing `validateElbowPoints(points)` → re-route from `[0, 0]` to last point.
    - Self-bound elbow arrow with any coordinate `|coord| > 1e6` → reset to clean 4-point external loop around `boundElement`.

### 2.5 `AppState` & Library Migrations (`restoreAppState`, `restoreLibraryItems`)
22. **Legacy numeric `zoom`:** Accept either `{ value: number }` or legacy `number`, clamp `round(zoom, 6)` to `[0.1, 30]` (`getNormalizedZoom`).
23. **`gridSize` & `gridStep`:** Default `20` and `5`; round and clamp each to `[1, 100]`.
24. **Legacy string `openSidebar`:** Migrate string (e.g. `"library"`) to `{ "name": "default" }`; preserve object `{ name, tab }`.
25. **Legacy `isSidebarDocked`:** Migrate boolean to `defaultSidebarDockedPreference` *(fixing upstream overwrite bug — see Quirk #3)*.
26. **Tool & transient reset:** Validate `activeTool.type` against `AllowedExcalidrawActiveTools` (fallback `{ type: "selection" }`, disallow transient `eraser`/`laser`/`magicframe`), reset `cursorButton = "up"`, `editingFrame = null`, `activeTool.lastActiveTool = null`.
27. **Library `.excalidrawlib` v1 → v2 (`parseLibraryJSON` / `restoreLibraryItems`):**
    - Support both `version: 1` (`data.library: ExcalidrawElement[][]`) and `version: 2` (`data.libraryItems: LibraryItem[]`).
    - Wrap v1 bare element arrays into `{ id: randomId(), status: defaultStatus, created: nowMs, elements: restoreElements(nonDeleted) }`.

---

## 3. Verification Results Against Excalidraw `v0.18.1`

- **Reference Probe:** [spikes/s13_restore_migration/oracle_probe.ts](../../spikes/s13_restore_migration/oracle_probe.ts) + [generate_reference.mjs](../../spikes/s13_restore_migration/generate_reference.mjs) → [reference.json](../../spikes/s13_restore_migration/reference.json)
- **Pure-Dart Verifier:** [spikes/s13_restore_migration/restore_normalizer.dart](../../spikes/s13_restore_migration/restore_normalizer.dart) + [compare_reference.dart](../../spikes/s13_restore_migration/compare_reference.dart)
- **Command & Outcome:** `dart spikes/s13_restore_migration/compare_reference.dart` → **`3,072 / 3,072` checks passed, `0` failed** across:
  - 3 synthetic legacy & repair suites (`v1_draw_sharpness_boundIds`, `text_migrations`, `filters_dups_and_repairs`)
  - All 32 `.excalidraw` corpus fixtures in `test/fixtures/`
  - Opaque preservation of an unknown future element type (`future_widget_v9`)

---

## 4. Upstream `v0.18.1` Bugs / Edge Cases Found

1. **Crash when `points` is `undefined` on `line`/`arrow` (`sizeHelpers.ts:16`):** `restoreElements` calls `isInvisiblySmallElement(element)` *before* `restoreElement` fills missing `points`, throwing `TypeError: Cannot read properties of undefined (reading 'length')`. **Action for `T1.08`:** Check `points is! List` safely before `.length < 2`.
2. **`NaN` (`null`) `lineHeight` on legacy `"font"` text (`restore.ts:238–256`):** `restoreElement` extracts `fontSize` from `"font": "20px Virgil"` into a local variable *without* updating `element.fontSize` before calling `detectLineHeight(element)`, producing `NaN` (serialized as `null` in `24_legacy_v1_stroke_sharpness.oracle.json`). **Action for `T1.08`:** Pass the parsed `fontSize` (`20`) to `detectLineHeight`, yielding `1.25` instead of `NaN`.
3. **Dead `isSidebarDocked` migration (`restore.ts:682–709`):** `restoreAppState` migrates `isSidebarDocked` → `defaultSidebarDockedPreference` *before* the `defaultAppState` loop, which then overwrites `defaultSidebarDockedPreference` back to `false` when the new key is absent. **Action for `T1.08`:** Apply legacy `appState` migrations *after* or inside the default-coalescing step so `isSidebarDocked: true` is honored.
4. **Unknown future element types dropped (`restore.ts:380–384`):** Upstream returns `null` for unrecognized `type`. **Action for `T1.08`:** Preserve unknown element types opaquely per `PRD.md` Principle 2 and `T1.05`.
