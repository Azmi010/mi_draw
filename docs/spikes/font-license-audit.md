# Spike S0.8: Upstream Font License Audit & Cross-Platform Verification

- **Status:** Completed
- **Date:** 2026-11-27
- **Goal:** Verify each candidate font's license, version, and Reserved Font Name (RFN) directly from upstream sources, fetch original upstream TTF/OTF binaries (without converting Excalidraw `.woff2` assets), test cross-platform loading on real devices (`Android`, `iOS`, `Web`, `macOS`), and lock the final font bundling table for `mi_draw`.

---

## 1. Upstream Audit Summary (Final Font Table)

All licenses, copyright headers, SFNT `name`/`head`/`hhea`/`fvar` tables, and binary formats were inspected directly from upstream sources (`spikes/s08_font_audit/audit_upstream.mjs`, `audit_details.mjs`).

| Font (`FONT_FAMILY` ID) | Upstream Source | Verified Version | License | Reserved Font Name (RFN) | Upstream Format & Size | Bundle in `mi_draw`? | Rationale |
|---|---|---:|---|---|---|---|---|
| **Nunito** (`6`) | [google/fonts (`ofl/nunito`)](https://github.com/google/fonts/tree/main/ofl/nunito) / [googlefonts/nunito](https://github.com/googlefonts/nunito) | `3.602` | **SIL OFL 1.1** | None explicitly declared after copyright in `OFL.txt` (`Copyright 2014 The Nunito Project Authors`) | `Nunito[wght].ttf` (`276,932` bytes, variable `wght: 200–1000`, default `200`) | **YES** (`Nunito[wght].ttf`) | Verified OFL 1.1, unmodified upstream TTF, `hhea` (`1000` / `1011` / `-353`) matches `FontMetadata.ts`, `w500` parity `<= 0.05 px` across all platforms |
| **Lilita One** (`7`) | [google/fonts (`ofl/lilitaone`)](https://github.com/google/fonts/tree/main/ofl/lilitaone) / [googlefonts/lilitaone](https://github.com/googlefonts/lilitaone) | `1.002` | **SIL OFL 1.1** | **`Lilita`** (`OFL.txt`), **`"Lilita One"`** (TTF `name` table) | `LilitaOne-Regular.ttf` (`28,092` bytes) | **YES** (`LilitaOne-Regular.ttf`) | Verified OFL 1.1, unmodified upstream TTF (RFN respected because file is unmodified), `0.00 px` diff across all platforms |
| **Comic Shanns** (`8`) | [jesusmgg/comic-shanns-mono](https://github.com/jesusmgg/comic-shanns-mono) (fork of [shannpersand/comic-shanns](https://github.com/shannpersand/comic-shanns)) | `1.3.0` | **MIT** | N/A (MIT License; Copyright Shannon Miwa 2018, Jesus Gonzalez 2023) | `ComicShannsMono-Regular.ttf` (`127,748` bytes) & `.otf` (`183,488` bytes) | **YES** (`ComicShannsMono-Regular.ttf`) | Verified MIT, exact version `1.3.0` used by Excalidraw `v0.18.1`; TTF chosen over OTF (55 KB smaller), `0.00 px` diff across all platforms |
| **Excalifont** (`5`, default) | [plus.excalidraw.com/excalifont](https://plus.excalidraw.com/excalifont) & CDN `Excalifont-Regular.woff2` | `1.000` | **SIL OFL 1.1** | None in copyright line (`trademark: Excalifont is a trademark of Excalidraw`) | **`.woff2` only** (`52,296` bytes); **no official upstream TTF/OTF** | **NO** | Upstream publishes `.woff2` only. Android Skia/Minikin fails to decode `.woff2` (falls back to Roboto), and PRD forbids converting Excalidraw `.woff2` |
| **Virgil** (`1`, deprecated) | [excalidraw/virgil](https://github.com/excalidraw/virgil) | `1.0.0` | **SIL OFL 1.1** | **`Virgil`** (`LICENSE.md`) | **`.woff2` only** (`61,248` bytes) + `.vfj` FontLab source; **no TTF/OTF releases** | **NO** | Upstream publishes `.woff2` only + declares RFN `Virgil` (converting `.woff2` or compiling `.vfj` violates RFN if named `Virgil`); `.woff2` fails on Android |
| **Xiaolai SC** (`100`, CJK fallback) | [lxgw/kose-font](https://github.com/lxgw/kose-font) | `v3.126` | **SIL OFL 1.1** | None (`Copyright 2020-2024 LXGW`, `2014 Nozomi Seto`) | `Xiaolai-Regular.ttf` (`22,220,806` bytes ≈ **21.2 MB**) | **NO** | License is clean OFL 1.1, but bundling a 21.2 MB CJK TTF bloats every mobile app using `mi_draw`. Use OS CJK fallback + preserve stored `width`/`height` |
| **Assistant** (`4`, unused) | [google/fonts (`ofl/assistant`)](https://github.com/google/fonts/tree/main/ofl/assistant) | `3.000` | **SIL OFL 1.1** | **`'Source'`** (inherited from Adobe Source Sans Pro) | `Assistant[wght].ttf` (`99,496` bytes) | **NO** | License is clean OFL 1.1, but Excalidraw `v0.18.1` no longer uses slot `4` (`// leave 4 unused`) |
| **Cascadia Code** (`3`, deprecated) | [microsoft/cascadia-code](https://github.com/microsoft/cascadia-code) | `v2407.24` | **SIL OFL 1.1** | **`Cascadia Code`** (`LICENSE`) | Release zip (`150.5 MB` multi-variant archive) | **NO** | Previous ambiguity resolved: upstream is clearly SIL OFL 1.1 with RFN `Cascadia Code`. Excluded because deprecated in Excalidraw `v0.18.1` |
| **Liberation Sans** (`9`, `serverSide`) | [liberationfonts/liberation-fonts](https://github.com/liberationfonts/liberation-fonts) | `2.1.5` | **SIL OFL 1.1** | **`Liberation`**, **`Arimo`**, **`Tinos`**, **`Cousine`** | Source-only tags on GitHub (`assets: []`) | **NO** | Previous ambiguity resolved: v1.x was GPLv2+exception, v2.x (`2.1.5`) is SIL OFL 1.1 with RFNs. Excluded because `serverSide: true` in Excalidraw `v0.18.1` (not used client-side) |
| **Helvetica** (`2`, deprecated, `local`) | System font | — | Proprietary / OS | — | System | **NO** | Local OS font per PRD policy |
| **Segoe UI Emoji** (`1000`, `local`) | System font | — | Proprietary / OS | — | System | **NO** | Local OS emoji font per PRD policy |

**Total bundled font payload:** `276,932 + 28,092 + 127,748 = 432,772 bytes` (**~422.6 KB** across 3 unmodified upstream `.ttf` files).

---

## 2. Cross-Platform Device Verification Results

A probe app (`example/lib/s08_font_probe.dart`, archived results in `spikes/s08_font_audit/device_results.json`) measured `TextPainter.width` at `20px` against Chrome Canvas2D Excalidraw `v0.18.1` oracle widths on:
- **Android**: Samsung `SM A135F` (Android 14 / API 34)
- **iOS**: iPhone (`iOS 27.0.1`)
- **Web**: Google Chrome (`158.0`)
- **macOS**: Headless `flutter test` (`macOS 15.7.9`)

Sample string (`_sampleText`): `"Hello mi_draw — Papan gambar native 0123456789"`

| Probe Case | Chrome Oracle | Android (`SM A135F`) | iOS (`27.0.1`) | Web (`Chrome`) | `flutter test` (macOS) | Verdict |
|---|---:|---:|---:|---:|---:|---|
| `fallback` (`MissingFontXYZ`) | — | `457.363` | `486.465` | `457.041` | `920.000` (Ahem) | Baseline |
| `excalifont_woff2` (`FontLoader`) | `491.080` | **`457.363`** *(same as fallback!)* | `491.080` (`0.00`) | `491.080` (`0.00`) | `491.080` (`0.00`) | **Fails silently on Android** |
| `virgil_woff2` (`FontLoader`) | `511.060` | **`457.363`** *(same as fallback!)* | `511.060` (`0.00`) | `511.059` (`0.00`) | `511.060` (`0.00`) | **Fails silently on Android** |
| `nunito_loader_w200` (default axis) | — | `465.580` | `465.580` | `465.580` | `465.580` | Axis default is `200` |
| `nunito_loader_w500` (`FontWeight.w500`) | `479.520` | `479.520` (`0.001`) | `479.571` (`0.051`) | `479.520` (`0.001`) | `479.571` (`0.051`) | **PASS on all platforms** |
| `nunito_loader_var500` (`FontVariation`) | `479.520` | `479.520` (`0.001`) | `479.571` (`0.051`) | `479.520` (`0.001`) | `479.571` (`0.051`) | Identical to `FontWeight.w500` |
| `nunito_pubspec_w500` (`pubspec.yaml`) | `479.520` | `479.520` (`0.001`) | `479.571` (`0.051`) | `479.520` (`0.001`) | — | **PASS (`pubspec` == `FontLoader`)** |
| `lilita_loader` & `lilita_pubspec` | `442.320` | `442.320` (`0.000`) | `442.320` (`0.000`) | `442.320` (`0.000`) | `442.320` (`0.000`) | **PASS (`0.000 px` diff)** |
| `comic_loader` & `comic_pubspec` | `506.000` | `506.000` (`0.000`) | `506.000` (`0.000`) | `506.000` (`0.000`) | `506.000` (`0.000`) | **PASS (`0.000 px` diff)** |
| `cjk_emoji_fallback` (OS fallback) | — | `335.771` | `344.538` | `218.802` | — | OS fallback varies by platform |

### Key Technical Findings from Device Testing
1. **`.woff2` fails silently on Android:** `FontLoader.load()` does not throw on `.woff2` bytes on Android, yet Android's Skia/Minikin font manager ignores the payload and falls back to Roboto (`distinctFromFallback: false`). Meanwhile iOS (CoreText), macOS, and Chrome Web decode `.woff2` natively. Because Android is a Tier-1 platform, `.woff2` cannot be bundled as a universal `mi_draw` asset.
2. **Variable font `Nunito[wght].ttf` works cleanly via `FontWeight.w500`:** Even though `Nunito[wght].ttf` has `fvar.default = 200` (`ExtraLight`) and `name.fontFamily = "Nunito ExtraLight"`, passing `FontWeight.w500` produces the exact same `wght = 500` layout as `FontVariation('wght', 500)` on Android (`479.52`), iOS (`479.571`), Web (`479.52`), and macOS (`479.571`) whether loaded via `pubspec.yaml` `fonts:` or `FontLoader`.
3. **Zero discrepancy between `pubspec.yaml` `fonts:` and `FontLoader`:** All 3 bundled TTFs (`Nunito[wght].ttf`, `LilitaOne-Regular.ttf`, `ComicShannsMono-Regular.ttf`) produced identical metrics across both loading mechanisms.

---

## 3. Compliance & Implementation Notes (for `T0.05`, `T1.26`, `T5.08`)

1. **Bundled Assets (`T1.26`):**
   - Place the 3 unmodified upstream files under `lib/` or `assets/fonts/` declared in `pubspec.yaml` (`packages/mi_draw/...` resolution):
     - `Nunito[wght].ttf` (use `FontWeight.w500`, optionally also `fontVariations: [FontVariation('wght', 500)]`)
     - `LilitaOne-Regular.ttf`
     - `ComicShannsMono-Regular.ttf`
   - Do **not** rename, subset, or re-encode `LilitaOne-Regular.ttf` or `Nunito[wght].ttf` (preserves Original Version status under SIL OFL 1.1 so RFN `Lilita` / `Lilita One` remains valid).
   - Register internal package font families (e.g. `ExcalidrawNunito`, `ExcalidrawLilitaOne`, `ExcalidrawComicShanns`) or `packages/mi_draw` family descriptors cleanly; map `FONT_FAMILY.Excalifont` (`5`), `Virgil` (`1`), `Helvetica` (`2`), `Cascadia` (`3`), `Liberation Sans` (`9`) to fallback chain (e.g., optional user-registered custom font → `Nunito` / platform default sans/monospace) while **always preserving the original `fontFamily` integer on JSON round-trip**.
2. **Attribution (`T0.05` & `T5.08`):**
   - Include full `SIL OFL 1.1` text and copyright lines for **Nunito** and **Lilita One** (including `with Reserved Font Name Lilita`), and full **MIT License** text (`Copyright (c) 2018 Shannon Miwa`, `Copyright (c) 2023 Jesus Gonzalez`) for **Comic Shanns Mono** in `THIRD_PARTY_LICENSES` and `NOTICE`, plus bundle the per-font `OFL.txt` / `LICENSE.md` alongside the font assets so Condition 2 of OFL 1.1 is unambiguously satisfied.
3. **Documentation (`T1.42`):**
   - Document in `README.md` that `Excalifont` and `Virgil` are not bundled because upstream only publishes `.woff2` (unsupported on Android Skia/Minikin without format conversion), and `Xiaolai SC` (21.2 MB) is not bundled for mobile binary size reasons; stored `width`/`height` are preserved on render and host apps can optionally register custom TTFs if desired.
