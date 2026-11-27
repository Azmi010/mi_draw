# Spike S0.14: History, Delta & Sync-Compatible State Architecture

- **Status:** Completed
- **Date:** 2026-11-27
- **Reference Version:** `@excalidraw/excalidraw@0.18.1` (`v0.18.1`, commit `a2ec2889`)
- **Goal:** Study Excalidraw's `history.ts`, `store.ts`, `change.ts`, and `data/reconcile.ts`, evaluate candidate history architectures against `PRD.md` (`FR-08`, `FR-10`, `FR-11`, `NFR-01`) and `TASKS.md` (`T2.26`, `T2.27`, `T4.01`–`T4.06`), and choose a sync-compatible history architecture.

---

## 1. Decision

**Decision:** Adopt **Excalidraw's Property-Level Delta History + Structural Snapshot Store** (`Store` + `Snapshot` + `Delta<T>` + `ElementsChange` / `AppStateChange` + `History`) inside `lib/src/core/history/` and `lib/src/core/sync/`, **coupled with an explicit `CaptureUpdateAction` (`immediately`, `never`, `eventually`) and Figma-style `applyLatestChanges` conflict refresh.**

### Reasons
1. **Local Undo Never Overwrites Remote Peer Edits (`T4.06`):** Because `ElementsChange` stores *per-property* `Delta(deleted, inserted)` rather than full element/scene snapshots, undoing a local `backgroundColor` change leaves a remote peer's new elements or concurrent `strokeColor` change on the same element completely intact.
2. **Same-Property Multiplayer Convergence (`applyLatestChanges`):** When a remote peer modifies the *same* property between a local edit and a local `undo`/`redo`, `History.push` calls `entry.inverse().applyLatestChanges(prevElements)` so the pushed redo/undo entry captures the latest remote value instead of reverting to a stale pre-remote value (matching Figma's multiplayer undo semantics).
3. **Gesture Grouping (`T2.27`) & In-Progress Protection (`T4.05`):**
   - `CaptureUpdateAction.eventually` lets drag/resize/draw frames mutate the active `Scene` at 60 fps without pushing intermediate frames onto `undoStack`; pointer-up calls `Store.captureIncrement` once, collapsing the whole gesture into a single undoable entry.
   - `CaptureUpdateAction.never` + `Store.filterUncomittedElements` updates `Store.snapshot` on `applyRemoteChanges` without recording remote edits into local `undoStack` and without capturing un-committed local drag elements.
4. **Unified Infrastructure for `onChange` Deltas (`FR-10`, `T4.02`):** `Store` detects changed elements in $O(N)$ via `versionNonce` comparison (structural sharing in `Snapshot.maybeClone`, cloning only modified elements) and feeds both `History.record` (undo/redo) and `MiDrawController.onChange` (with `version`, `versionNonce`, `isDeleted`, `index` retained for external sync).
5. **Memory Efficiency (`NFR-01` / `NFR-04`):** Unchanged elements share references across `Snapshot`s and `HistoryEntry` stacks only retain changed property maps, avoiding $O(\text{entries} \times 2000)$ deep scene copies.

### Rejected Alternatives
| Alternative | Why Rejected |
|---|---|
| **Full Scene Snapshot Stack** | Undoing local work overwrites remote changes (`T4.06` fails); cannot produce granular `onChange` deltas (`FR-10`); heavy memory on 2,000-element scenes. |
| **CRDT (Yjs / Automerge) inside `core/`** | Violates `PRD.md` Non-Goals & Design Principle 1 (Excalidraw schema `version` + `versionNonce` tie-break is the source of truth, not a custom CRDT log); breaks `.excalidraw` round-trip simplicity. |

---

## 2. How Excalidraw `v0.18.1` History/Store/Reconcile Works

### 2.1 Upstream Module Map
| File (`v0.18.1`) | LOC | Role | Target in `mi_draw` |
|---|---:|---|---|
| `store.ts` | 443 | `Store`, `Snapshot`, `CaptureUpdateAction`, `filterUncomittedElements` | `lib/src/core/history/store.dart` |
| `change.ts` | 1,569 | `Delta<T>`, `AppStateChange`, `ElementsChange` (`added`/`removed`/`updated`, `resolveConflicts`, `redrawTextBoundingBoxes`, `reorderElements`, `redrawBoundArrows`) | `lib/src/core/history/delta.dart`, `elements_change.dart`, `app_state_change.dart` |
| `history.ts` | 210 | `History` (`undoStack`, `redoStack`, `record`, `undo`, `redo`), `HistoryEntry` | `lib/src/core/history/history.dart` |
| `data/reconcile.ts` | 118 | `reconcileElements` (`version` > wins, `versionNonce` `<` tie-break, active-edit guard, fractional index ordering) | `lib/src/core/sync/reconcile.dart` |

All four modules are **100% pure Dart** (no Flutter / `dart:ui` dependency).

### 2.2 Key Lifecycle & Invariants
1. **`Store.snapshot` & `versionNonce` diffing (`store.ts:265–443`):**
   - `Snapshot.maybeClone` checks `prev.id !== next.id || prev.versionNonce !== next.versionNonce` right-to-left (fast path for newly added elements).
   - If an element disappeared from `nextElements` (e.g. purged remotely), `createElementsSnapshot` synthesizes `{ ...prev, isDeleted: true }` rather than hard-deleting it from the snapshot, so `History` can still restore it on `undo`.
2. **`ElementsChange` invariants (`change.ts:853–885`):**
   - `added`: `deleted.isDeleted === true && !inserted.isDeleted`
   - `removed`: `!deleted.isDeleted && inserted.isDeleted === true`
   - `updated`: `!!deleted.isDeleted === !!inserted.isDeleted`
   - Strips `{ id, updated, version, versionNonce, seed }` (`stripIrrelevantProps`) for undo/redo comparisons (`applyTo` uses `newElementWith` to bump `version` & `versionNonce` cleanly so peers accept the undo!).
   - `boundElements` arrays are diffed by element `id` (`Delta.diffArrays` / `Delta.mergeArrays`) so concurrent arrow bindings on the same box don't clobber each other on undo.
3. **`AppStateChange` & `redoStack` preservation (`history.ts:50–55`):**
   - Only non-empty `ElementsChange` clears `redoStack`. Standalone `AppStateChange` (e.g. clicking canvas to clear `selectedElementIds`) pushes onto `undoStack` *without* clearing `redoStack`.
   - `AppStateChange.filterInvisibleChanges` strips selection/group/linear/cropping IDs referencing deleted elements; if a `HistoryEntry` produces `containsVisibleChange == false`, `History.perform` loops and pops the next entry automatically so the user never needs multiple `Ctrl+Z` presses for invisible entries.
4. **Reconciliation (`data/reconcile.ts:19–118`):**
   - `shouldDiscardRemoteElement`: discards remote element if local element is currently being edited (`editingTextElement`, `resizingElement`, `newElement` — and in `mi_draw` `T4.05`, any active pointer gesture target), OR `local.version > remote.version`, OR `(local.version === remote.version && local.versionNonce < remote.versionNonce)`.
   - Orders merged elements with `orderByFractionalIndex` and repairs conflicts with `syncInvalidIndices`.

---

## 3. Verification Results Against Excalidraw `v0.18.1`

- **Node Reference Probe:** [spikes/s14_history_delta/oracle_probe.ts](../../spikes/s14_history_delta/oracle_probe.ts) + [generate_reference.mjs](../../spikes/s14_history_delta/generate_reference.mjs) → [reference.json](../../spikes/s14_history_delta/reference.json)
- **Pure-Dart Prototype:** [spikes/s14_history_delta/history_store.dart](../../spikes/s14_history_delta/history_store.dart) + [compare_reference.dart](../../spikes/s14_history_delta/compare_reference.dart)
- **Command & Outcome:** `dart spikes/s14_history_delta/compare_reference.dart` → **`100 / 100` checks passed, `0` failed** across 4 scenarios:
  1. **Singleplayer + Selection Preservation:** Undo `r2`, clear selection (`redoStack` remains intact), redo `r2` restores both `r2` and `selectedElementIds`.
  2. **Multiplayer Disjoint Element & Property Edits:** Remote adds `r2` + modifies `r1.strokeColor` (`#ffff00`); local undo/redo toggles `r1.backgroundColor` (`transparent ↔ #ff0000`) without touching `r2` or `r1.strokeColor`.
  3. **Multiplayer Same-Property (`applyLatestChanges`):** Local `transparent → #ff0000 → #0000ff`, remote `→ #ffff00`, local undo `→ #ff0000`, remote `→ #ee82ee`, local redo `→ #ffff00`, local undo `→ #ee82ee`, local undo `→ transparent`.
  4. **In-Progress Uncommitted Gesture Guard:** `Store.filterUncomittedElements` excludes an uncommitted local drag element from `Store.snapshot` while keeping it alive in the active scene when a remote update arrives.

---

## 4. Implementation Roadmap Notes (`M2` & `M4`)

- **M2 (`T2.26`–`T2.27`):** Implement `Store`, `Snapshot`, `Delta`, `ElementsChange`, `AppStateChange`, and `History` in `lib/src/core/history/` with `CaptureUpdateAction` (`immediately`, `eventually`, `never`). Wire `eventually` for drag/resize/rotate/freedraw move ticks and `immediately` on pointer-up/commit so each gesture is 1 undo step. Defer `resolveConflicts` binding/container hooks until `T3.01`–`T3.06` land, keeping the extension point in `ElementsChange.applyTo`.
- **M4 (`T4.01`–`T4.06`):**
  - **Crucial separation:** `ElementsChange` (for undo/redo) strips `version`, `versionNonce`, `updated`, `seed` and bumps `version` on undo/redo; **sync `onChange` deltas (`T4.01`/`T4.02`)** must emit the *post-mutation element snapshots/partials including `id`, `version`, `versionNonce`, `isDeleted`, `index`* so `reconcileElements` on peers has authoritative version metadata.
  - Enforce `Store.filterUncomittedElements` + `CaptureUpdateAction.never` inside `applyRemoteChanges` (`T4.05`) so remote updates never pollute local `undoStack` or drop in-flight local gestures.
