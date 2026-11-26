# Spike S0.7: Text Measurement (`TextPainter` vs Excalidraw)

- **Status:** Completed
- **Date:** 2026-11-26
- **Goal:** Compare Flutter `TextPainter` layout metrics against Chrome Canvas2D Excalidraw `v0.18.1` measurements and stored `width`/`height` values across candidate fonts, define the measurement/re-measurement strategy, and propose geometric tolerances.

---

## 1. Benchmark Setup

- **Excalidraw Reference (`spikes/s07_text_measurement/measure_excalidraw.mjs`):** Measured 40 samples (5 fonts × 8 text cases: English, Indonesian, multiline, `14px`, `36px`, numbers/punctuation, CJK + emoji, long wrap text) in real headless Chrome Canvas2D using Excalidraw `v0.18.1` `.woff2` font assets and exact font descriptors (including `weight: 500` for `Nunito`, `lineHeight` per `FontMetadata.ts`, and `Xiaolai`/`Segoe UI Emoji` fallback chains).
- **Flutter `TextPainter` (`spikes/s07_text_measurement/text_painter_spike_test.dart`):** Loaded upstream TTFs via `FontLoader` for the three candidate fonts that publish native `.ttf`/`.otf` files upstream:
  - `Nunito` (`Nunito[wght].ttf` at `FontWeight.w500`, `lineHeight: 1.35`)
  - `Lilita One` (`LilitaOne-Regular.ttf`, `lineHeight: 1.15`)
  - `Comic Shanns` (`ComicShannsMono-Regular.ttf`, `lineHeight: 1.25`)
- **Upstream `.woff2`-only finding:** `Excalifont` and `Virgil` upstream only publish `.woff2` (`Excalifont-Regular.woff2`, `Virgil.woff2`), which Flutter's `FontLoader`/asset pipeline cannot load directly without conversion (forbidden for OFL fonts with Reserved Font Names per PRD policy, to be finalized in `S0.8`). Their Chrome Canvas2D metrics were still recorded to quantify fallback drift.

---

## 2. Observed Comparison Results

### 2.1 Exact-Font Latin Samples (7 Samples per Font: `14px`, `20px`, `36px`, Multiline, Punctuation)

| Font | Weight / `lineHeight` | Width Diff Range (`tpW` vs `exW`) | Height Diff (`TextStyle.height`) | Height Diff (`StrutStyle(forceStrutHeight: true)`) |
|---|---|---|---:|---:|
| **Nunito** | `w500` / `1.35` | `0.01–0.12 px` (`0.00%–0.02%`) | `0.00–0.40 px` | `0.00–0.40 px` |
| **Lilita One** | `w400` / `1.15` | `0.00 px` (`0.00%`) | `0.00–0.40 px` | `0.00–0.40 px` |
| **Comic Shanns** | `w400` / `1.25` | `0.00 px` (`0.00%`) | `0.00–0.50 px` | **`2.50–12.00 px`** |

Key takeaways:
1. **Latin advance-width parity is near-exact when the same TTF is loaded:** `0.00 px` for `Lilita One` and `Comic Shanns Mono`, and `<= 0.12 px` (`<= 0.02%`) for `Nunito`.
2. **Do NOT use `StrutStyle(forceStrutHeight: true)` with `height: lineHeight`:** On `Comic Shanns Mono`, `StrutStyle` produced `21.00 px` instead of `25.00 px` at `20px` (`4.00 px` error per line, `12.00 px` across 3 lines) because `StrutStyle.height` scales the font's intrinsic metric ratio rather than `fontSize`. Using `TextStyle(height: lineHeight)` matched `fontSize * lineHeight` within Skia's integer pixel rounding (`<= 0.50 px`).
3. **Skia integer rounding on `TextPainter.height`:** `TextPainter.height` rounds fractional line heights to integer pixels (e.g., `14 * 1.35 = 18.90 → 19.00`, `36 * 1.35 = 48.60 → 49.00`, `14 * 1.25 = 17.50 → 18.00`), producing `0.10–0.50 px` drift vs Excalidraw's exact floating-point `fontSize * lineHeight * lineCount`.

### 2.2 CJK / Emoji & Fallback Font Drift

| Scenario | Observed Drift vs Excalidraw Chrome |
|---|---|
| `cjk_emoji` (`手绘白板 🎨 mi_draw 日本語テスト ✨`) in `flutter test` (missing CJK/emoji font) | `126.66 px` (`36.66%`) for `Nunito`, `198.90 px` (`58.46%`) for `Lilita One`, `126.66 px` (`34.45%`) for `Comic Shanns` |
| `Excalifont` (Chrome `471.58 px`) vs `Nunito` fallback (`437.71 px`) on `medium_id` | `33.87 px` (`7.18%`) narrower |
| `Excalifont` (Chrome `876.20 px`) vs `Nunito` fallback (`844.74 px`) on `indonesian_wrap_source` | `31.46 px` (`3.59%`) narrower |

---

## 3. Recommended Strategy

1. **Always preserve and trust stored `element.width` and `element.height` on load and read-only rendering (`v0.1+`):**
   - Never re-measure existing `text` elements when opening `.excalidraw` files (unless `width` or `height` is missing/zero on malformed input).
   - Why: Re-measuring on load would shift bounding boxes, container-bound text centering, arrow anchors, and wrapped line breaks—especially for CJK/emoji, OS fallback fonts, or unbundled fonts (`Excalifont`, `Virgil`, `Helvetica`, `Cascadia`).
2. **Compute `textHeight` analytically:**
   - Follow Excalidraw's `getTextHeight` formula: `lineCount * fontSize * lineHeight`, and paint lines at explicit `y = i * (fontSize * lineHeight)` offsets rather than relying on `TextPainter.height` integer rounding or `StrutStyle`.
   - For wrapped text (`autoResize: false` or container-bound text), render within stored `element.width` using Excalidraw's line-breaking rules (`textWrapping.ts`) or `TextPainter.layout(maxWidth: element.width)` with stored box clipping/alignment.
3. **When to re-measure (`v0.2+` editor):**
   - Only re-measure and update `width`/`height` when the user actively edits the text string, changes `fontSize`/`fontFamily`/`lineHeight`, or resizes a text container (`v0.3`).
   - Do not mark `width`/`height` dirty simply from opening or panning a scene.

---

## 4. Proposed Tolerances

| Metric | Condition | Proposed Tolerance |
|---|---|---|
| **Height (analytical `lineCount * fontSize * lineHeight`)** | All fonts | `0.0 px` |
| **Height (raw `TextPainter.height`)** | Bundled TTF fonts | `<= 0.5 px` per line (`<= 1.0 px` total) |
| **Width (Latin, exact bundled TTF)** | `Nunito` (`w500`), `Lilita One`, `Comic Shanns Mono` | `<= 0.5 px` (or `<= 0.5%`, observed `<= 0.12 px`) |
| **Width (unbundled/fallback fonts or CJK/Emoji)** | Fallback font or OS CJK/Emoji shaping | Exempt from strict pixel parity on render (use stored `width`/`height`); `±10%` informational bound for Latin fallback |

---

## 5. Risks & Follow-Ups

- **`Nunito` weight `500`:** Excalidraw uses `weight: 500` (Medium) for `Nunito`, not `400` (Regular). Ensure `TextStyle` sets `FontWeight.w500` whenever `fontFamily == 6` (`Nunito`).
- **Next step (`S0.8`):** Audit upstream font licenses (`Excalifont`, `Virgil`, `Nunito`, `Lilita One`, `Comic Shanns`, `Xiaolai`) and finalize which TTF/OTF files can be legally bundled in `mi_draw`.
