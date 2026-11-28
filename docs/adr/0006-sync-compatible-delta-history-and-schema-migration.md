# ADR-0006: Sync-Compatible Property-Level Delta History & `restore` Migration Policy

- **Status:** Accepted
- **Date:** 2026-11-27
- **Related Spikes:** [restore-migration.md](../spikes/restore-migration.md), [history-delta.md](../spikes/history-delta.md)

## Context

`mi_draw` must support accurate undo/redo while remaining ready for multiplayer synchronization via `onChange` deltas and `applyRemoteChanges` based on `version`/`versionNonce` (`FR-08`, `FR-10`, `FR-11`), without excessive memory usage or clobbering concurrent local/remote edits. Additionally, `.excalidraw` loading must normalize legacy schema versions while preserving unknown fields and element types (`PRD.md` Principle 2).

## Decision

### A. History & Sync Architecture (`lib/src/core/history/` & `lib/src/core/sync/`, `T2.26`, `T4.01`–`T4.06`)
1. **Adopt Excalidraw `v0.18.1`'s Property-Level Delta History + Structural Snapshot Store:**
   - Implement `Store`, `Snapshot`, `Delta<T>`, `ElementsChange` (`added`, `removed`, `updated`), `AppStateChange`, and `History` (`undoStack`, `redoStack`).
   - Group pointer/gesture ticks into a single undo step via `CaptureUpdateAction` (`eventually` during drag/draw, `immediately` on commit/pointer-up, `never` for remote updates).
2. **Multiplayer Undo Conflict Resolution (`applyLatestChanges`):**
   - On every `History.push` / `undo` / `redo`, execute `entry.inverse().applyLatestChanges(prevElements)` so undo only reverts properties owned by the local user without overwriting other properties or newly added elements from remote peers, and never reverts to stale pre-remote values.
3. **In-Progress Edit Protection (`filterUncomittedElements` & `reconcile`):**
   - `applyRemoteChanges` uses `CaptureUpdateAction.never` + `Store.filterUncomittedElements` and `reconcileElements` (higher `version` wins, lower `versionNonce` tie-break, deferring overwrites on elements currently being edited locally).
4. **Separation of `ElementsChange` (History) vs. `onChange` Delta (Sync):**
   - `ElementsChange` in the undo/redo stack ignores `version`, `versionNonce`, `updated`, and `seed` so property diffs stay accurate and new `version`/`versionNonce` values are minted on undo/redo.
   - The public `onChange` sync stream (`T4.01`–`T4.02`) **must include post-mutation snapshots/deltas with `id`, `version`, `versionNonce`, `isDeleted`, and `index`** so peers can reconcile validly.

### B. Legacy File Normalization Policy (`lib/src/core/serialization/restore`, `T1.08`)
1. Implement all v1→v2 normalization rules from `S0.13` (`selection` filtering, negative dimensions, `strokeSharpness` → `roundness`, `boundElementIds` → `boundElements`, `"draw"` → `"line"`, non-zero linear `points[0]` normalization, dangling `frameId`/`containerId`/binding cleanup, `zoom`/`gridSize`/`openSidebar` migration, and `.excalidrawlib` v1→v2).
2. **Intentional divergences from Excalidraw `v0.18.1`:**
   - **Unknown element types (`T1.05`):** Unlike upstream which discards them (`return null`), `mi_draw` **must preserve unknown element types opaquely** along with all their fields for lossless round-tripping.
   - **Fixes for 3 upstream `v0.18.1` bugs:** handle `undefined`/non-list `points` on linear elements without crashing; pass parsed `fontSize` from `"font"` strings into `detectLineHeight` so `lineHeight` does not become `NaN`/`null`; run `isSidebarDocked` migration after `appState` defaults are populated so `true` is not overwritten back to `false`.

## Rationale

- Full-scene snapshots fail `T4.06` (overwriting remote edits on undo) and waste memory on 2,000-element scenes, while internal CRDTs (Yjs/Automerge) conflict with PRD Non-Goals and Excalidraw's `version`/`versionNonce` model.
- Both pure-Dart prototypes were verified directly against Excalidraw `v0.18.1` modules (`3,072/3,072` checks on `restore` and `100/100` checks on `history`).

## Consequences

- Two separate delta representations share the `Store` change-detection pipeline: `HistoryEntry` (version-agnostic property deltas for undo/redo) and `MiDrawChange` payloads (versioned post-mutation elements for sync `onChange`).
- `resolveConflicts` for bound containers/arrows during undo/redo will be enabled incrementally once `T3.01`–`T3.06` land.
