# ADR-0011: v1.0 Stabilization — Embedded Scene Codec, Spatial Index, & `MiDrawUiTokens`

- **Status:** Accepted
- **Date:** 2026-12-30
- **Source:** M5 (`T5.01`–`T5.09`)

## Context

Prior to freezing `mi_draw` `1.0.0`, four final architectural areas had to be
settled without breaking the pure-Dart boundary of `lib/src/core/`:

1. **Self-contained exports (`T5.01`):** Users expect PNG and SVG exports to
   round-trip full Excalidraw scene JSON cleanly without pulling in platform-
   specific zlib plugins.
2. **2,000-element viewport culling (`T5.02`):** Linear scans over all elements
   per frame became the main bottleneck once `ShapeCache` already cached path
   geometry.
3. **Cohesive built-in editor UI (`T5.05a`–`T5.05e`):** Built-in overlays
   needed consistent Excalidraw-inspired floating island styling across light
   and dark modes, mobile and desktop layouts, and accessible touch targets.
4. **Public API freeze (`T5.06`):** Template artifacts (`class Calculator`) had
   to be removed and stable entry points documented before committing to semver.

## Decisions

1. **Pure-Dart `zlib_codec.dart` + `scene_embed.dart`:** Embed and extract
   scene payloads directly inside PNG (`tEXt`/`iTXt`) and SVG metadata comments
   using a pure-Dart zlib codec inside `lib/src/core/serialization/`, keeping
   `core/` free of Flutter and native dependencies.
2. **`SpatialIndex` + cached `SceneRenderIndex`:** Maintain a reusable spatial
   index alongside `ShapeCache` so viewport queries avoid $O(N)$ full-scene
   scans during pan/zoom while keeping invalidation tied to element mutations.
   Verified on Android (`--profile` warm `p50 = 11.183 ms`, `p95 = 14.811 ms`)
   and Web Edge (`0/90` frames over `16.67 ms`) for 2,000 elements.
3. **Shared `MiDrawUiTokens` design system:** Centralize colors, borders,
   shadows, radii, spacing, and typography for light and dark themes in
   `MiDrawUiTokens` and compose overlays from `MiDrawIsland`,
   `MiDrawSectionHeader`, and `MiDrawOverlayDivider`. Enforce `>= 44 dp` touch
   targets (with the single documented `32×32 dp` exception on the library
   tile corner remove badge).
4. **Semver API freeze (`1.0.0`):** Remove `class Calculator`, lock the exports
   of `mi_draw.dart`, `render.dart`, `editor.dart`, and `src/core/core.dart`
   in [docs/api-reference.md](../api-reference.md), and treat non-exported
   files under `lib/src/**` as internal implementation details.

## Consequences

- `mi_draw` remains 100% pure Dart in `core/` and supports full PNG/SVG scene
  round-trips across mobile, web, and desktop.
- Pan/zoom on 2,000-element scenes stays within the 60 fps frame budget.
- Breaking changes to frozen public symbols are deferred to `2.0.0+`.
