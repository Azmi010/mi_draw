# ADR-0010: M4 Sync Reconciliation, Tie-Break Index Convergence, & Collaborator Overlay

- **Status:** Accepted
- **Date:** 2026-12-25
- **Source:** M4 (`T4.01`–`T4.12`)

## Context

In **M4 (`v0.4`)**, `mi_draw` adds transport-agnostic collaboration primitives
without bundling a backend server: versioned outbound deltas (`MiDrawChange`),
deterministic reconciliation (`reconcileElements` / `reconcileDeltas`),
sync-aware history, view-only mode, remote cursor/laser overlays, and advanced
export filtering.

During `T4.07` property and fuzz testing across 2 and 3 clients, we discovered a
subtle convergence divergence: when two clients independently repaired colliding
fractional `index` keys locally (without bumping `version`/`versionNonce`), each
could mint a different key (for example `'a1G'` vs `'a18'`). Because
`shouldDiscardRemoteElement` previously discarded remote updates whenever
`(version, versionNonce)` matched, subsequent anti-entropy syncs could never
converge those peers on the same `index` (and in some topologies, `id` order).

## Decision

1. **Transport-agnostic delta envelope (`mi_draw/delta`)**:
   - Outbound `MiDrawChange` envelopes are throttled via `DeltaThrottler`,
     validated on `fromJson`, and never echoed when produced by
     `applyRemoteChange` / `applyRemoteElements`.
2. **Deterministic conflict & index tie-breaking**:
   - Primary precedence follows Excalidraw: `activeLocalElementIds` protects
     in-progress local edits, higher `version` wins, and lower `versionNonce`
     breaks equal-version ties.
   - When `version` and `versionNonce` are identical (e.g. after local
     collision repair), `shouldDiscardRemoteElement` deterministically prefers
     a valid fractional `index` over invalid/missing, and then the
     lexicographically smaller key.
   - Pure element-wise conflict resolution (`sortAndRepairIndices: false`) is
     associative; `orderAndRepairFractionalIndices` runs as a deterministic
     projection after merging.
3. **Pure-Dart collaborator presence model + isolated overlay layer**:
   - `MiDrawCollaborator` lives in `lib/src/core/sync/` with zero Flutter or
     `dart:ui` dependencies, using scene coordinates.
   - `CollaboratorOverlayPainter` renders remote cursors, name badges, press
     indicators, and fading laser trails inside a `RepaintBoundary` +
     `IgnorePointer` overlay above interactive previews so presence updates
     never invalidate element caches or block gestures.
4. **Live view-only mode**:
   - `MiDrawConfig(viewMode: true)` / `controller.setViewMode(enabled: true)`
     blocks all local mutations and editing shortcuts while keeping navigation,
     export, and `applyRemoteChange` active for live read-only viewers.

## Consequences

- Multi-client property and fuzz tests (idempotency, commutativity,
  associativity, and 2/3-client shuffled/duplicated/partitioned delivery)
  converge reliably with strictly valid, strictly ordered fractional indices.
- `lib/src/core/` stays strictly free of Flutter and `dart:ui` imports.
- Host apps can plug in any transport (WebSocket, WebRTC, Supabase, Firestore,
  or in-memory testing as shown in `example/lib/local_sync_demo.dart`).
