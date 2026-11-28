# S0.15 — Minimum Flutter/Dart SDK & Web Renderer Support

**Status:** Completed  
**Installed & Verified Toolchain:** `Flutter 3.50.0` (channel `stable`, revision `ab2912035e`, `2026-11-09`) • `Dart 3.14.0` • `Google Chrome 158.0.8127.36`  
**Web Probe Artifacts:** [`spikes/s15_web_renderer/web_probe_app.dart`](../../spikes/s15_web_renderer/web_probe_app.dart), [`spikes/s15_web_renderer/run_web_probe.mjs`](../../spikes/s15_web_renderer/run_web_probe.mjs), [`spikes/s15_web_renderer/results_web.json`](../../spikes/s15_web_renderer/results_web.json)

---

## 1. SDK Constraint Decision (for `T0.02`)

### Initial Workspace State
| File / Package | `dart` / `sdk` Constraint | `flutter` Constraint | Notes |
|---|---|---|---|
| Root [`pubspec.yaml`](../../pubspec.yaml) | `^3.14.0` | `">=1.17.0"` | `flutter create` template placeholder; inconsistent with `sdk: ^3.14.0` |
| Root [`pubspec.lock`](../../pubspec.lock) | `>=3.14.0 <4.0.0` | `>=3.18.0-18.0.pre.54` | Transitive dependency floor + `flutter_lints: 6.0.0` / `lints: 6.1.0` |
| `flutter_lints: 6.0.0` & `lints: 6.1.0` | `^3.8.0` | — | Lowest floor for lints v6 used in the repo |
| [`example/pubspec.yaml`](../../example/pubspec.yaml) | `^3.14.0` | — | Uses `material_ui: ^1.1.0` & Dart dot-shorthands (`main.dart`) |
| `material_ui: 1.11.1` (`example` dependency) | `^3.13.0` | `">=3.47.0"` | Used only by `example/`, not the core `mi_draw` library |

### Recommendations for `T0.02`
1. **Core package constraints (`pubspec.yaml`) — Verified Baseline (Recommended default):**
   ```yaml
   environment:
     sdk: ^3.14.0
     flutter: ">=3.50.0"
   ```
   **Rationale:**
   - Removes the `sdk: ^3.14.0` + `flutter: ">=1.17.0"` mismatch in [`pubspec.yaml`](../../pubspec.yaml).
   - Aligns constraints with the exact SDK version verified across all spikes (`S0.4`–`S0.15`) on local machines and initial CI (avoiding untested compatibility claims on older Flutter releases).
   - Guarantees legacy `--web-renderer` HTML is completely gone, `dart2wasm` (`--wasm` / SkWasm) is stable, and required canvas APIs (`dart:ui`, `PictureRecorder.toImage()`, `TextLeadingDistribution.even`, `PointerDeviceKind.trackpad`, default Android/iOS Impeller) are consistently available.

2. **Public Compatibility Floor Option (if wider pub.dev adoption on older Flutter is desired later):**
   - `sdk: ^3.8.0` and `flutter: ">=3.32.0"` is the theoretical lowest floor still compatible with `flutter_lints: ^6.0.0` / `lints: ^6.1.0`, `dart:js_interop`, stable `--wasm` on Web, and default Impeller on Android/iOS — **provided** `lib/` depends only on `package:flutter/widgets.dart` (no `material_ui`), avoids Dart `>=3.10` language features (like dot-shorthands), and **is verified in a CI matrix** on that floor version before lowering.
   - [`example/pubspec.yaml`](../../example/pubspec.yaml) still requires at least `sdk: ^3.13.0` / `flutter: ">=3.47.0"` (or `^3.14.0` / `">=3.50.0"`) because `material_ui: 1.11.1` requires `sdk: ^3.13.0` & `flutter: ">=3.47.0"`, and `example/lib/main.dart` uses dot-shorthands.

---

## 2. Web Renderer Testing (`Flutter 3.50.0` / `Chrome 158.0.8127.36`)

### Web Renderer Ecosystem Changes in Flutter 3.50.0
From `flutter build web --help`:
- The legacy `--web-renderer` option (**HTML renderer**) **no longer exists** in Flutter `3.50.0`.
- Only two official build modes remain:
  1. **CanvasKit (`dart2js`)** — default `flutter build web` (`--profile` build: `6.5s`).
  2. **SkWasm (`dart2wasm` + JS fallback)** — `flutter build web --wasm` (`--profile` build: `9.2s`).

### S0.15 Probe Results (`1024x768`, `dpr: 2`, Headless Chrome)
Probe [`web_probe_app.dart`](../../spikes/s15_web_renderer/web_probe_app.dart) compared CanvasKit (`dart2js`), SkWasm without isolation headers, and SkWasm with `COOP: same-origin` + `COEP: require-corp` headers across:
1. 32-bit PRNG parity `RoughRandom.next()` against 600 draws in [`rng_reference.json`](../../spikes/s04_rough_part1/rng_reference.json).
2. Cold build of `500` & `2,000` rough elements.
3. `CustomPainter` rendering (`Path` cache + `1x` viewport culling for `500` and `2,000` elements, plus zoomed-out `500` all-visible).
4. Offscreen PNG export via `PictureRecorder.toImage(800, 600)`.
5. Multi-line `TextPainter` layout (`maxWidth: 220`).

| Metric | CanvasKit (`dart2js`) | SkWasm (`no COOP/COEP`) | SkWasm (`COOP/COEP`) |
|---|---|---|---|
| `isWasm` (`identical(1, 1.0)` false) | `false` (`true`) | `true` (`false`) | `true` (`false`) |
| `crossOriginIsolated` / `SharedArrayBuffer` | `false` / `false` | `false` / `false` | `true` / `true` |
| `pageErrors` / `consoleErrors` | `0` / `0` | `0` / `0` | `0` / `0` |
| `RoughRandom` parity (`600` draws vs JS oracle) | **`maxDiff: 0`** | **`maxDiff: 0`** | **`maxDiff: 0`** |
| Cold build `500` / `2,000` elements | `22 ms` / `40 ms` | `23 ms` / `34 ms` | `22 ms` / `33 ms` |
| `500_path_cache_culled_1x` (`avgDrawn: 48.36`, total p50 / p95) | `4.5 / 6.5 ms` (`2.17% >16.67ms`) | `4.0 / 6.0 ms` (`0% >16.67ms`) | `4.281 / 8.93 ms` (`0% >16.67ms`) |
| `2000_path_cache_culled_1x` (`avgDrawn: 48.62`, total p50 / p95) | `4.5 / 5.6 ms` (`0% >16.67ms`) | `4.101 / 5.1 ms` (`0% >16.67ms`) | `4.434 / 4.91 ms` (`0% >16.67ms`) |
| `500_path_cache_all_visible` (`avgDrawn: 500`, build p50 / total p50 / p95) | `8.3 / 12.801 / 18.0 ms` (`14.71% >16.67ms`) | `3.101 / 7.199 / 13.0 ms` (`2.86% >16.67ms`) | `3.04 / 8.154 / 22.319 ms` (`6.90% >16.67ms`) |
| PNG export (`PictureRecorder.toImage` + `toByteData`) | Valid (`33,208 B`, **`169 ms`**) | Valid (`39,428 B`, **`107 ms`**) | Valid (`39,428 B`, **`14 ms`**) |
| `TextPainter` layout (`220x75`, `3` lines) | `220 x 75`, `3` | `220 x 75`, `3` | `220 x 75`, `3` |

### Integration with Other Web Spike Results (`Chrome 158.0.8127.36`)
- **Gesture & Input (S0.10, [`spikes/s10_gesture/results_web.json`](../../spikes/s10_gesture/results_web.json)):** Wheel zoom (`46` `mouseWheel` events), clean 1-stroke pan/draw (`shapesDrawn: 1`, `strayStrokesLeaked: 0`).
- **Text Editor (S0.11, [`spikes/s11_text_editor/results_web.json`](../../spikes/s11_text_editor/results_web.json)):** `4/4` inline text edits committed, `internalScrollEvents: 0`, `lineWrapReflowMismatches: 0`.

### Web Analysis
1. **32-bit PRNG parity is safe across `dart2js` and `dart2wasm`:** `RoughRandom.next()` (`(48271 * seed).toSigned(32)`) produces `maxDiff: 0` on both runtimes despite differing `identical(int, double)` semantics (`true` in `dart2js`, `false` in `dart2wasm`). Hard requirement for `core/`: avoid `identical(num, ...)` and non-`.toSigned(32)`/`toUnsigned(32)` JS bit-ops.
2. **SkWasm significantly outperforms CanvasKit on dense scenes & PNG export:**
   - In the heaviest case (`500_path_cache_all_visible`), Dart `build p50` drops ~2.7x (`3.04–3.10 ms` on SkWasm vs. `8.30 ms` on CanvasKit).
   - With `COOP` + `COEP` headers enabled (`crossOriginIsolated: true`, `SharedArrayBuffer: true`), `PictureRecorder.toImage()` + PNG encoding drops from **`169 ms`** (CanvasKit) and **`107 ms`** (single-threaded SkWasm) to **`14 ms`** (~12x faster than CanvasKit).
3. **`COOP`/`COEP` & Non-Chromium Browsers:**
   - SkWasm (`flutter build web --wasm`) **still works without `COOP`/`COEP`** (single-threaded worker, still faster than CanvasKit for builds & PNG export).
   - Multi-threaded `COOP`/`COEP` requires `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: require-corp` server headers, which can block cross-origin assets lacking CORP/CORS or third-party auth popups in host apps. Therefore, **`mi_draw` must function fully on CanvasKit and single-threaded SkWasm without requiring `COOP`/`COEP`**; header configuration is left to the host app.
   - Browsers without WasmGC support (e.g., older Safari) automatically fall back to CanvasKit (`dart2js`) via `flutter_bootstrap.js` when built with `--wasm`.

---

## 3. Platform Support Notes (`PRD.md` Section 7)

| Platform | PRD Priority | Actual Test Status | Renderer / Runtime | Mandatory Technical Notes |
|---|---|---|---|---|
| **Android** | Primary | Verified on `SM A135F` (`S0.9`, [`perf-cache.md`](perf-cache.md)) | Impeller / Skia | Use lazy `Path` cache + viewport culling; on `SM A135F` (`android-arm`), `500_path_cache_all_visible` drops below 60 fps (`total p50/p95 = 107.63 / 118.95 ms`), while `2000_path_cache_culled_1x` reaches `total p50 = 15.73 ms` (`p95 = 19.76 ms`). Avoid excessive per-frame `saveLayer`/shadows. |
| **iOS** | Primary | Verified on `Badi’s iPhone` (`S0.9`, [`perf-cache.md`](perf-cache.md)) | Impeller (Metal) | `500_path_cache_culled_1x` (`total p50/p95 = 1.92 / 2.51 ms`, `0% >16.67ms`) & `2000_path_cache_culled_1x` (`total p50/p95 = 3.83 / 4.41 ms`, `0% >16.67ms`) run smoothly. Re-test physical keyboard/IME during `T3.05` implementation. |
| **Web** | Primary | Verified on `Chrome 158.0.8127.36` (`S0.10`, `S0.11`, `S0.15`) | CanvasKit (`dart2js`) & SkWasm (`dart2wasm`) | HTML renderer is unsupported (removed in Flutter `3.50`). Keep `core/` free of `identical(int, double)` and `dart:io`; support CanvasKit fallback on browsers without WasmGC / `SharedArrayBuffer`. Mobile browsers (iOS Safari / Android Chrome) were not directly tested in S0.15 — smoke-check recommended during Web M1–M3. |
| **Desktop** (`macOS`, `Windows`, `Linux`) | Best-effort | Not specifically tested in spikes (`macOS` detected in `flutter devices`) | Skia / Impeller | `example/` template already includes `macos`, `windows`, `linux` runners. Keyboard shortcuts & mouse pointers (`S0.10`) are compatible by design; smoke test during M2/M3 UI integration. |
