# ADR-0003: Verified Font Bundling Policy, Fallback, & License Attribution

- **Status:** Accepted
- **Date:** 2026-11-27
- **Related Spike:** [font-license-audit.md](../spikes/font-license-audit.md)

## Context

Excalidraw `v0.18.1` uses several font families (`Excalifont`, `Virgil`, `Nunito`, `Lilita One`, `Comic Shanns`, `Xiaolai SC`, plus legacy `Helvetica`, `Cascadia`, `Liberation Sans`, and system fallback `Segoe UI Emoji`). PRD policy forbids modifying/converting OFL-licensed fonts that carry a Reserved Font Name (RFN) and requires upstream license verification before bundling.

## Decision

1. **Bundle exactly 3 unmodified upstream `.ttf` files (total `432,772` bytes / `~422.6 KB`):**
   - `Nunito[wght].ttf` (`v3.602`, **SIL OFL 1.1**, no explicit RFN, `276,932` bytes) — rendered with `FontWeight.w500` (or `FontVariation('wght', 500)`).
   - `LilitaOne-Regular.ttf` (`v1.002`, **SIL OFL 1.1**, RFN `Lilita` / `"Lilita One"`, `28,092` bytes) — bundled unmodified without binary renaming to preserve OFL Original Version status.
   - `ComicShannsMono-Regular.ttf` (`v1.3.0`, **MIT**, `127,748` bytes).
2. **Do not bundle other fonts:**
   - **Excalifont (`5`) & Virgil (`1`):** Upstream only publishes `.woff2`. Device testing (`S0.8`) proved `.woff2` **fails silently on Android (`SM A135F`)** and falls back to Roboto, while converting `.woff2` to `.ttf` is forbidden by PRD policy (and violates RFN `Virgil` if keeping its original name).
   - **Xiaolai SC (`100`):** Clean SIL OFL 1.1 license (`v3.126`), but `Xiaolai-Regular.ttf` is **`22.2 MB` (~21.2 MB)**; CJK rendering relies on OS fallback fonts.
   - **Cascadia Code (`3`) & Liberation Sans (`9`):** Upstream licenses are both verified as SIL OFL 1.1 (resolving initial ambiguity), but excluded because `Cascadia` is deprecated and `Liberation Sans` is `serverSide`-only in Excalidraw `v0.18.1`.
   - **Assistant (`4`), Helvetica (`2`), Segoe UI Emoji (`1000`):** Unused / OS system fonts.
3. **`fontFamily` Preservation & Fallback Chain:**
   - The original `fontFamily` ID in text element JSON is **always preserved** on round-trip even when the font is not bundled.
   - Render fallback order: optional host-app-registered custom font → matching bundled font (`Nunito` for hand-drawn/sans fallback, `Comic Shanns Mono` for monospace fallback) → OS system fonts (CJK/Emoji).
4. **Attribution Requirements (`T0.05`, `T1.26`, `T5.08`):**
   - Include full `SIL OFL 1.1` text (including the `with Reserved Font Name Lilita` line) and `MIT` license text for all three fonts in `THIRD_PARTY_LICENSES` and `NOTICE`, plus bundle each font's `OFL.txt` / `LICENSE.md` alongside the font assets to satisfy SIL OFL 1.1 Condition 2.

## Rationale

- The three selected TTFs tested identically (`<= 0.051 px` on Android `SM A135F`, iOS `27.0.1`, Chrome Web `158.0`, and `flutter test` macOS), whether loaded via `pubspec.yaml` or `FontLoader`.
- Lack of `.woff2` decoding in Android Skia/Minikin makes bundling `.woff2` non-viable for Android as a Tier-1 platform.
- Excluding `Xiaolai-Regular.ttf` keeps the package footprint under `~450 KB` instead of bloating past `21 MB`.

## Consequences

- `Excalifont` (Excalidraw web default) or `Virgil` text from web files opened in `mi_draw` renders using a fallback font (e.g., `Nunito`) while preserving stored `width`/`height` dimensions (per ADR-0002).
- Host applications can optionally register custom TTF fonts via the font loader/configuration API (`T1.26`) without modifying `mi_draw`.
