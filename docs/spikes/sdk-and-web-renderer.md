# S0.15 — Minimum Flutter/Dart SDK & Web Renderer Support

**Status:** Selesai  
**Toolchain Terpasang & Teruji:** `Flutter 3.50.0` (channel `stable`, revision `ab2912035e`, `2026-11-09`) • `Dart 3.14.0` • `Google Chrome 158.0.8127.36`  
**Artifact Uji Web:** [`spikes/s15_web_renderer/web_probe_app.dart`](../../spikes/s15_web_renderer/web_probe_app.dart), [`spikes/s15_web_renderer/run_web_probe.mjs`](../../spikes/s15_web_renderer/run_web_probe.mjs), [`spikes/s15_web_renderer/results_web.json`](../../spikes/s15_web_renderer/results_web.json)

---

## 1. Keputusan Constraint SDK (untuk `T0.02`)

### Kondisi Awal Workspace
| File / Paket | Constraint `dart` / `sdk` | Constraint `flutter` | Catatan |
|---|---|---|---|
| Root [`pubspec.yaml`](../../pubspec.yaml) | `^3.14.0` | `">=1.17.0"` | Placeholder template `flutter create`; kontradiktif dengan `sdk: ^3.14.0` |
| Root [`pubspec.lock`](../../pubspec.lock) | `>=3.14.0 <4.0.0` | `>=3.18.0-18.0.pre.54` | Transitive dependency floor + `flutter_lints: 6.0.0` / `lints: 6.1.0` |
| `flutter_lints: 6.0.0` & `lints: 6.1.0` | `^3.8.0` | — | Floor terendah untuk lint v6 yang dipakai repo |
| [`example/pubspec.yaml`](../../example/pubspec.yaml) | `^3.14.0` | — | Memakai `material_ui: ^1.1.0` & dot-shorthands Dart (`main.dart`) |
| `material_ui: 1.11.1` (dependency `example`) | `^3.13.0` | `">=3.47.0"` | Hanya dipakai oleh `example/`, bukan library inti `mi_draw` |

### Rekomendasi untuk `T0.02`
1. **Constraint paket inti (`pubspec.yaml`) — Baseline Teruji (Direkomendasikan sebagai default):**
   ```yaml
   environment:
     sdk: ^3.14.0
     flutter: ">=3.50.0"
   ```
   **Alasan:**
   - Menghilangkan mismatch `sdk: ^3.14.0` + `flutter: ">=1.17.0"` pada [`pubspec.yaml`](../../pubspec.yaml).
   - Menyelaraskan constraint dengan satu-satunya versi SDK yang benar-benar diverifikasi oleh seluruh spike (`S0.4`–`S0.15`) di mesin & CI awal (tidak mengklaim kompatibilitas pada versi Flutter lama yang belum diuji).
   - Menjamin `--web-renderer` HTML legacy sudah hilang sepenuhnya, `dart2wasm` (`--wasm` / SkWasm) stabil, serta API yang dibutuhkan kanvas (`dart:ui`, `PictureRecorder.toImage()`, `TextLeadingDistribution.even`, `PointerDeviceKind.trackpad`, Impeller default Android/iOS) tersedia konsisten.

2. **Opsi Floor Kompatibilitas Publik (jika nanti ingin membuka adopsi ke Flutter lebih lama di pub.dev):**
   - `sdk: ^3.8.0` dan `flutter: ">=3.32.0"` adalah floor teoretis terendah yang masih kompatibel dengan `flutter_lints: ^6.0.0` / `lints: ^6.1.0`, `dart:js_interop`, `--wasm` stabil di Web, dan Impeller default di Android/iOS — **dengan syarat** library `lib/` tetap hanya bergantung pada `package:flutter/widgets.dart` (tanpa `material_ui`), menghindari fitur bahasa Dart `>=3.10` (seperti dot-shorthands), dan **diverifikasi di matriks CI** pada versi floor tersebut sebelum diturunkan.
   - [`example/pubspec.yaml`](../../example/pubspec.yaml) tetap wajib minimal `sdk: ^3.13.0` / `flutter: ">=3.47.0"` (atau `^3.14.0` / `">=3.50.0"`) karena `material_ui: 1.11.1` mensyaratkan `sdk: ^3.13.0` & `flutter: ">=3.47.0"`, serta `example/lib/main.dart` memakai dot-shorthands.

---

## 2. Pengujian Renderer Web (`Flutter 3.50.0` / `Chrome 158.0.8127.36`)

### Perubahan Ekosistem Renderer Web di Flutter 3.50.0
Dari `flutter build web --help`:
- Opsi legacy `--web-renderer` (**HTML renderer**) **sudah tidak ada** di Flutter `3.50.0`.
- Hanya tersedia dua mode build resmi:
  1. **CanvasKit (`dart2js`)** — default `flutter build web` (`--profile` build: `6.5s`).
  2. **SkWasm (`dart2wasm` + JS fallback)** — `flutter build web --wasm` (`--profile` build: `9.2s`).

### Hasil Probe S0.15 (`1024x768`, `dpr: 2`, Headless Chrome)
Probe [`web_probe_app.dart`](../../spikes/s15_web_renderer/web_probe_app.dart) membandingkan CanvasKit (`dart2js`), SkWasm tanpa header isolasi, dan SkWasm dengan header `COOP: same-origin` + `COEP: require-corp` untuk:
1. Paritas PRNG 32-bit `RoughRandom.next()` terhadap 600 draw pada [`rng_reference.json`](../../spikes/s04_rough_part1/rng_reference.json).
2. Cold build `500` & `2,000` elemen rough.
3. Render `CustomPainter` (`Path` cache + viewport culling `1x` untuk `500` dan `2,000` elemen, serta zoom-out `500` elemen terlihat sekaligus).
4. Export PNG offscreen lewat `PictureRecorder.toImage(800, 600)`.
5. Layout `TextPainter` multi-baris (`maxWidth: 220`).

| Metrik | CanvasKit (`dart2js`) | SkWasm (`no COOP/COEP`) | SkWasm (`COOP/COEP`) |
|---|---|---|---|
| `isWasm` (`identical(1, 1.0)` false) | `false` (`true`) | `true` (`false`) | `true` (`false`) |
| `crossOriginIsolated` / `SharedArrayBuffer` | `false` / `false` | `false` / `false` | `true` / `true` |
| `pageErrors` / `consoleErrors` | `0` / `0` | `0` / `0` | `0` / `0` |
| `RoughRandom` parity (`600` draws vs JS oracle) | **`maxDiff: 0`** | **`maxDiff: 0`** | **`maxDiff: 0`** |
| Cold build `500` / `2,000` elemen | `22 ms` / `40 ms` | `23 ms` / `34 ms` | `22 ms` / `33 ms` |
| `500_path_cache_culled_1x` (`avgDrawn: 48.36`, total p50 / p95) | `4.5 / 6.5 ms` (`2.17% >16.67ms`) | `4.0 / 6.0 ms` (`0% >16.67ms`) | `4.281 / 8.93 ms` (`0% >16.67ms`) |
| `2000_path_cache_culled_1x` (`avgDrawn: 48.62`, total p50 / p95) | `4.5 / 5.6 ms` (`0% >16.67ms`) | `4.101 / 5.1 ms` (`0% >16.67ms`) | `4.434 / 4.91 ms` (`0% >16.67ms`) |
| `500_path_cache_all_visible` (`avgDrawn: 500`, build p50 / total p50 / p95) | `8.3 / 12.801 / 18.0 ms` (`14.71% >16.67ms`) | `3.101 / 7.199 / 13.0 ms` (`2.86% >16.67ms`) | `3.04 / 8.154 / 22.319 ms` (`6.90% >16.67ms`) |
| PNG export (`PictureRecorder.toImage` + `toByteData`) | Valid (`33,208 B`, **`169 ms`**) | Valid (`39,428 B`, **`107 ms`**) | Valid (`39,428 B`, **`14 ms`**) |
| `TextPainter` layout (`220x75`, `3` lines) | `220 x 75`, `3` | `220 x 75`, `3` | `220 x 75`, `3` |

### Integrasi Hasil Spike Web Lainnya (`Chrome 158.0.8127.36`)
- **Gesture & Input (S0.10, [`spikes/s10_gesture/results_web.json`](../../spikes/s10_gesture/results_web.json)):** Zoom wheel (`46` event `mouseWheel`), 1-stroke pan/draw bersih (`shapesDrawn: 1`, `strayStrokesLeaked: 0`).
- **Text Editor (S0.11, [`spikes/s11_text_editor/results_web.json`](../../spikes/s11_text_editor/results_web.json)):** `4/4` edit teks inline berhasil commit, `internalScrollEvents: 0`, `lineWrapReflowMismatches: 0`.

### Analisis Hasil Web
1. **Paritas PRNG 32-bit aman di `dart2js` dan `dart2wasm`:** `RoughRandom.next()` (`(48271 * seed).toSigned(32)`) menghasilkan `maxDiff: 0` di kedua runtime meski semantik `identical(int, double)` berbeda (`true` di `dart2js`, `false` di `dart2wasm`). Syarat mutlaknya untuk kode `core/`: hindari `identical(num, ...)` atau bit-op JS non-`.toSigned(32)`/`toUnsigned(32)`.
2. **SkWasm unggul signifikan untuk scene padat & export PNG:**
   - Pada kasus terberat (`500_path_cache_all_visible`), `build p50` Dart turun ~2.7x (`3.04–3.10 ms` di SkWasm vs `8.30 ms` di CanvasKit).
   - Dengan header `COOP` + `COEP` aktif (`crossOriginIsolated: true`, `SharedArrayBuffer: true`), `PictureRecorder.toImage()` + PNG encoding turun dari **`169 ms`** (CanvasKit) dan **`107 ms`** (SkWasm single-threaded) menjadi **`14 ms`** (~12x lebih cepat dari CanvasKit).
3. **Catatan `COOP`/`COEP` & Browser Non-Chromium:**
   - SkWasm (`flutter build web --wasm`) **tetap berfungsi tanpa `COOP`/`COEP`** (single-threaded worker, tetap lebih cepat daripada CanvasKit di build & PNG export).
   - Mode multi-threaded `COOP`/`COEP` memerlukan header server `Cross-Origin-Opener-Policy: same-origin` dan `Cross-Origin-Embedder-Policy: require-corp`, yang dapat memblokir embed asset cross-origin tanpa CORP/CORS atau popup auth pihak ketiga pada app host. Karena itu, **paket `mi_draw` harus berjalan penuh di CanvasKit dan SkWasm single-threaded tanpa mewajibkan `COOP`/`COEP`**; konfigurasi header diserahkan ke host app.
   - Browser yang belum mendukung WasmGC (mis. Safari versi lama) secara otomatis di-fallback oleh `flutter_bootstrap.js` ke CanvasKit (`dart2js`) bila dibuild dengan `--wasm`.

---

## 3. Catatan Dukungan Platform (`PRD.md` Section 7)

| Platform | Prioritas PRD | Status Uji Aktual | Renderer / Runtime | Catatan Teknis Wajib |
|---|---|---|---|---|
| **Android** | Utama | Terverifikasi di `SM A135F` (`S0.9`, [`perf-cache.md`](perf-cache.md)) | Impeller / Skia | Pakai lazy `Path` cache + viewport culling; pada `SM A135F` (`android-arm`), `500_path_cache_all_visible` turun di bawah 60 fps (`total p50/p95 = 107.63 / 118.95 ms`), sedangkan `2000_path_cache_culled_1x` mencapai `total p50 = 15.73 ms` (`p95 = 19.76 ms`). Hindari `saveLayer`/shadow berlebih per frame. |
| **iOS** | Utama | Terverifikasi di `Badi’s iPhone` (`S0.9`, [`perf-cache.md`](perf-cache.md)) | Impeller (Metal) | `500_path_cache_culled_1x` (`total p50/p95 = 1.92 / 2.51 ms`, `0% >16.67ms`) & `2000_path_cache_culled_1x` (`total p50/p95 = 3.83 / 4.41 ms`, `0% >16.67ms`) lancar. Perlu uji ulang teks/keyboard/IME fisik saat implementasi `T3.05`. |
| **Web** | Utama | Terverifikasi di `Chrome 158.0.8127.36` (`S0.10`, `S0.11`, `S0.15`) | CanvasKit (`dart2js`) & SkWasm (`dart2wasm`) | HTML renderer tidak didukung (dihapus di Flutter `3.50`). Wajib jaga kode `core/` bebas ketergantungan `identical(int, double)` dan `dart:io`; dukung CanvasKit fallback jika browser tidak mendukung WasmGC / `SharedArrayBuffer`. Browser mobile (iOS Safari / Android Chrome) belum diuji langsung pada S0.15 — disarankan smoke-check saat milestone Web/M1–M3. |
| **Desktop** (`macOS`, `Windows`, `Linux`) | Best-effort | Belum diuji khusus di spike (`macOS` terdeteksi di `flutter devices`) | Skia / Impeller | Template `example/` sudah memiliki runner `macos`, `windows`, `linux`. Shortcut keyboard & pointer mouse (`S0.10`) kompatibel secara desain, perlu smoke test saat integrasi UI M2/M3. |
