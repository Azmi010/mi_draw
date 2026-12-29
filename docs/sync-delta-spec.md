# Sync Delta Format Specification (`mi_draw` v0.4)

- **Status:** Accepted (T4.01)
- **Date:** 2026-12-24
- **Reference Excalidraw Version:** `@excalidraw/excalidraw@0.18.1` (document schema `v2`)
- **Related Documents:**
  - [PRD.md](../PRD.md) (`FR-10`, `FR-11`, `NFR-03`)
  - [TASKS.md](../TASKS.md) (`T4.01`–`T4.07`)
  - [ADR-0006](./adr/0006-sync-compatible-delta-history-and-schema-migration.md)
  - [Spike S0.14: History & Delta](./spikes/history-delta.md)

---

## 1. Purpose & Scope

This document defines the **sync delta** wire format (`MiDrawChange` and `MiDrawElementDelta`) emitted by `MiDrawController.onChange` (`T4.02`) and consumed by `reconcileElements` (`T4.03`–`T4.04`) and `applyRemoteChanges` (`T4.05`).

### In scope
- Required per-element metadata contract: `id`, `version`, `versionNonce`, `isDeleted`, `index`, and `updated`.
- Pure-Dart & JSON envelope structure (`lib/src/core/sync/`, zero Flutter/`dart:ui` imports).
- Strict separation between **sync deltas** (versioned, for network/other clients) and **history deltas** (`ElementsChange`, unversioned, for local undo/redo).
- Reconciliation rules, coalescing/throttling, echo-loop prevention, and edge-case handling.

### Out of scope
- Transport protocols (WebSocket, WebRTC, HTTP, Firestore, etc.).
- Collaboration servers, authentication, or persistent storage.
- Internal CRDT merging (Yjs/Automerge) — Excalidraw's `version` + `versionNonce` model remains the single source of truth (`PRD.md` Non-Goals & Principle 1).

---

## 2. Separation of `Sync Delta` vs. `History Delta`

Per [ADR-0006](./adr/0006-sync-compatible-delta-history-and-schema-migration.md), both share the `Store` change-detection pipeline ($O(N)$ `versionNonce` diffing), but use distinct representations:

| Aspect | History Delta (`ElementsChange`) | Sync Delta (`MiDrawChange`) |
|---|---|---|
| Location | `lib/src/core/history/` | `lib/src/core/sync/` (`T4.02`–`T4.05`) |
| Purpose | Local undo/redo stack (`History`) | `onChange` events & cross-client reconciliation |
| Granularity | Property-level (`PropDelta`: `deleted`/`inserted`) | Post-mutation element snapshot (`ExcalidrawElement`) |
| `id`, `version`, `versionNonce`, `updated`, `seed` | **Stripped** (`ElementsChange.strippedProps`) | **Must be preserved** intact |
| Mutation on undo/redo | Generates new `version`, `versionNonce`, `updated` via `bumpElementVersion` | Re-emitted as a new change so peers receive it |
| Effect of remote changes | `CaptureUpdateAction.never` (excluded from `undoStack`) | Not echoed back to outbound `onChange` |

> **Why post-mutation element snapshots are used for wire deltas:** `reconcileElements` in Excalidraw `v0.18.1` operates per element (comparing `version` and `versionNonce` on complete elements). Sending full element snapshots eliminates *partial state* risk when packets arrive out of order or a peer does not yet have the element, and guarantees round-trip compatibility with opaque element types (`embeddable`, `iframe`, `magicframe`, or future types).

---

## 3. Required Per-Element Metadata

Every element in a sync delta must carry the following fields (matching `ExcalidrawElement` in `lib/src/core/model/excalidraw_element.dart`):

| Field | Type | Invariant | Source in `mi_draw` |
|---|---|---|---|
| `id` | `String` | Non-empty, unique per element in a scene. Never changes during the element's lifetime. | `ExcalidrawElement.id` |
| `version` | `int` | Monotonically increasing (`>= 1`). Every local mutation (including soft-delete, undo, redo) increments `version` by at least `+1`. | `bumpElementVersion` / `mutateElement` |
| `versionNonce` | `int` | Non-negative 31-bit integer (`0 <= n < 0x7fffffff`), compatible with Excalidraw's `randomInteger()`. **Must differ** from the previous value when `version` is bumped. | `generateVersionNonce(exclude: prev)` |
| `isDeleted` | `bool` | Soft-delete tombstone. Deleted elements are **not removed** from deltas or `Store.snapshot`; they are sent with `isDeleted: true`. | `softDeleteElement` |
| `index` | `String?` | Base-62 fractional-index z-order key (`'0'..'9','A'..'Z','a'..'z'`), valid per `fractional_index.dart`. | `lib/src/core/z_order/` |
| `updated` | `int` | Epoch milliseconds timestamp when the mutation occurred. **Informational only**; never used for conflict resolution. | `DateTime.now().millisecondsSinceEpoch` |

---

## 4. Data Structures & JSON Schema

### 4.1 Element Operation Kind (`MiDrawElementDeltaOp`)

```text
added    : element did not exist in the previous snapshot (or changed from isDeleted: true -> false)
updated  : element existed and remained isDeleted: false, with changed versionNonce/properties
removed  : element changed from isDeleted: false -> true (soft-delete tombstone)
```

### 4.2 Change Source (`MiDrawChangeSource`)

```text
local    : direct user mutation on this instance (draw, drag, style, delete, paste, etc.)
history  : mutation from local undo() or redo() (still bumps version & emits to peers)
remote   : mutation from applyRemoteChanges() (does NOT trigger outbound echo by default)
```

### 4.3 `MiDrawChange` Envelope

Each `onChange` event carries a `MiDrawChange` envelope:

| Field | Type | Required | Description |
|---|---|---|---|
| `type` | `String` | Yes | Constant `"mi_draw/delta"`. |
| `schemaVersion` | `int` | Yes | Current delta format version: `1`. |
| `source` | `String` | Yes | `"local"`, `"history"`, or `"remote"`. |
| `timestamp` | `int` | Yes | Epoch ms when the delta batch was created (informational). |
| `isCommitted` | `bool` | Yes | `true` for final commits (`CaptureUpdateAction.immediately`); `false` for interactive frames (`CaptureUpdateAction.eventually`). |
| `deltas` | `List<MiDrawElementDelta>` | Yes | List of post-mutation element deltas (unique per `id` after coalescing). |
| `elements` | `List<Map<String, Object?>>?` | No | Optional full scene snapshot (populated when listeners request snapshots alongside deltas, `T4.02`). |
| `files` | `Map<String, BinaryFileData>?` | No | Optional added/updated `BinaryFiles` referenced by new `image` elements. |

### 4.4 `MiDrawElementDelta` Item

| Field | Type | Required | Description |
|---|---|---|---|
| `op` | `String` | Yes | `"added"`, `"updated"`, or `"removed"`. |
| `id` | `String` | Yes | Must match `element.id`. |
| `version` | `int` | Yes | Must match `element.version`. |
| `versionNonce` | `int` | Yes | Must match `element.versionNonce`. |
| `isDeleted` | `bool` | Yes | Must match `element.isDeleted`. |
| `index` | `String?` | No | Must match `element.index` (when present). |
| `element` | `Map<String, Object?>` | Yes | Full JSON representation from `ExcalidrawElement.toJson()` (including unknown properties). |

> **Controlled redundancy:** `id`, `version`, `versionNonce`, `isDeleted`, and `index` are duplicated at the top level of `MiDrawElementDelta` so routers, transports, and servers can inspect, filter, or deduplicate deltas **without** parsing the full `element` payload.

### 4.5 Example JSON Payload

```json
{
  "type": "mi_draw/delta",
  "schemaVersion": 1,
  "source": "local",
  "timestamp": 1766549000000,
  "isCommitted": true,
  "deltas": [
    {
      "op": "added",
      "id": "el-rect-1",
      "version": 1,
      "versionNonce": 1048576,
      "isDeleted": false,
      "index": "a0",
      "element": {
        "id": "el-rect-1",
        "type": "rectangle",
        "x": 100,
        "y": 120,
        "width": 200,
        "height": 100,
        "angle": 0,
        "strokeColor": "#1e1e1e",
        "backgroundColor": "transparent",
        "fillStyle": "solid",
        "strokeWidth": 2,
        "strokeStyle": "solid",
        "roughness": 1,
        "opacity": 100,
        "seed": 42,
        "version": 1,
        "versionNonce": 1048576,
        "index": "a0",
        "isDeleted": false,
        "groupIds": [],
        "frameId": null,
        "roundness": { "type": 3 },
        "boundElements": null,
        "updated": 1766549000000,
        "link": null,
        "locked": false
      }
    },
    {
      "op": "updated",
      "id": "el-rect-2",
      "version": 4,
      "versionNonce": 883219,
      "isDeleted": false,
      "index": "a1",
      "element": {
        "id": "el-rect-2",
        "type": "rectangle",
        "x": 360,
        "y": 120,
        "width": 160,
        "height": 90,
        "version": 4,
        "versionNonce": 883219,
        "index": "a1",
        "isDeleted": false,
        "updated": 1766549000000
      }
    },
    {
      "op": "removed",
      "id": "el-note-old",
      "version": 7,
      "versionNonce": 512093,
      "isDeleted": true,
      "index": "a2",
      "element": {
        "id": "el-note-old",
        "type": "text",
        "version": 7,
        "versionNonce": 512093,
        "index": "a2",
        "isDeleted": true,
        "updated": 1766549000000
      }
    }
  ]
}
```

*(Standard fields on `el-rect-2` and `el-note-old` are abbreviated in the example above; the actual implementation always emits the full `toJson()` output.)*

---

## 5. Reconciliation Contract (`T4.03`–`T4.05`)

Conflict resolution rules match `reconcileElements` in Excalidraw `v0.18.1`:

1. **In-progress local edit protection (`T4.05`):**
   A remote element is **temporarily skipped** while its `id` is actively being edited locally (e.g. `editingTextElement`, active resize/rotate/move/freedraw target, or `newElement`).
2. **`version` comparison:**
   - `local.version > remote.version` → keep `local`.
   - `remote.version > local.version` → accept `remote`.
3. **`versionNonce` tie-break (when `local.version == remote.version`):**
   - `local.versionNonce < remote.versionNonce` → keep `local` (**smaller `versionNonce` wins**, matching Excalidraw `v0.18.1`).
   - `remote.versionNonce < local.versionNonce` → accept `remote`.
   - `local.versionNonce == remote.versionNonce` → identical (idempotent no-op).
4. **New remote elements:**
   If `id` does not exist locally, accept the remote element (including when `isDeleted: true`, so tombstones are preserved and deleted elements are not resurrected during subsequent reconciliations).
5. **Z-order / `index` ordering (`T4.04`):**
   - Reconciled output is sorted with `orderByFractionalIndex`.
   - If two elements have colliding or invalid `index` keys, `syncInvalidIndices` runs deterministically so all clients converge on the same order.

---

## 6. Coalescing, Throttling & Echo-Loop Prevention (`T4.02`)

1. **Per-`id` coalescing:**
   If the same element mutates multiple times within a throttle window (e.g. 60 Hz drag ticks), only the **latest** delta (highest `version` / latest `versionNonce`) is emitted.
2. **Operation transitions during coalescing:**
   - `added` + `updated` → stays `added` (with the latest element).
   - `added` + `removed` → sent as `removed` if `added` was already flushed earlier, or **dropped** if both occurred in the same buffer window before the first flush.
   - `updated` + `removed` → becomes `removed` (with the latest element).
   - `removed` + `added` (e.g. undoing a delete within the same batch) → becomes `updated` or `added` with the latest `version`.
3. **Commit flush:**
   `CaptureUpdateAction.immediately` events (e.g. pointer-up) should allow immediate flushing so peers receive the final committed state without waiting for the throttle timer.
4. **Echo-loop prevention:**
   Mutations from `applyRemoteChanges` use `CaptureUpdateAction.never` and `source: remote`, so they **must not** be re-emitted as outbound local deltas.

---

## 7. Edge Cases & Validation

| Case | Required Behavior |
|---|---|
| Negative or missing `version` in incoming payload | Normalize to at least `1` (or reject the item if the JSON payload is corrupt). |
| Out-of-range or missing `versionNonce` | Treated as `0` for comparison only when tolerant parsing is enabled; new local mutations must produce `0 <= n < 0x7fffffff`. |
| `embeddable`, `iframe`, `magicframe`, or future element `type` | Preserved as `ExcalidrawOpaqueElement` and forwarded intact with all unknown properties (`T1.05`). |
| Header metadata (`id`/`version`/`versionNonce`/`isDeleted`) mismatches inner `element` fields | **Reject** the delta item (validation error) or emit a diagnostic; never silently mix conflicting metadata. |
| Clock skew (`updated` differs across devices) | Ignored by reconciliation; conflicts are decided strictly by `version` and `versionNonce`. |
| `isDeleted: true` arrives for an unknown local `id` | Still accepted as a tombstone (not rendered) to stay consistent with global state. |
| Out-of-order / duplicate packet delivery | **Idempotent**, because `version` + `versionNonce` comparison is deterministic and commutative. |

---

## 8. Pure-Dart Type Design (`lib/src/core/sync/`, `T4.02`–`T4.05`)

All types live in `lib/src/core/sync/` with zero `package:flutter` or `dart:ui` imports:

- `enum MiDrawElementDeltaOp { added, updated, removed }`
- `enum MiDrawChangeSource { local, history, remote }`
- `class MiDrawElementDelta` — `op`, `id`, `version`, `versionNonce`, `isDeleted`, `index`, `element` (`ExcalidrawElement`), `toJson()`, `fromJson()`
- `class MiDrawChange` — `type` (`'mi_draw/delta'`), `schemaVersion` (`1`), `source`, `timestamp`, `isCommitted`, `deltas`, `files`, `snapshotElements` (optional), `toJson()`, `fromJson()`
- `reconcileElements(...)` — pure function in `lib/src/core/sync/reconcile.dart` (`T4.03`–`T4.04`).

---

## 9. Completion Summary (`T4.01`)

- [x] Required metadata contract (`id`, `version`, `versionNonce`, `isDeleted`, `index`, `updated`) documented.
- [x] JSON & pure-Dart envelope format documented with examples.
- [x] Separation from `ElementsChange` (history) established per ADR-0006.
- [x] Reconciliation, coalescing/throttling, loop prevention, and edge cases specified as the foundation for `T4.02`–`T4.07`.
