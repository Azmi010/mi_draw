# Benchmark Baseline (`T0.09`)

- **Date:** 2026-11-28
- **Toolchain:** `Dart 3.14.0` (`Flutter 3.50.0` stable)
- **Harness:** `tool/benchmark/scene_generator.dart`, `tool/benchmark/frame_timer.dart`, `tool/benchmark/flutter_frame_probe.dart`, `tool/benchmark/run_vm_bench.dart`

## 1. Dart VM Baseline (`dart run tool/benchmark/run_vm_bench.dart`, macOS)

| Scenario | JSON Size | Generate + Encode | JSON Decode | Culling Scan (`p50` / `p95` / `max`) |
|---|---:|---:|---:|---|
| **500 elements** (`30` visible) | `230,215 B` | `10.913 ms` | `8.694 ms` | `0.000 / 0.022 / 0.078 ms` (`0% >16.67ms`) |
| **2,000 elements** (`108` visible) | `910,010 B` | `9.365 ms` | `6.856 ms` | `0.003 / 0.055 / 0.080 ms` (`0% >16.67ms`) |

## 2. Real Device & Web Baseline (`--profile`, from Spikes `S0.9` & `S0.15`)

Reference `CustomPainter` rendering numbers (`ShapeCache` + `1x` viewport culling, 90 pan/zoom frames after 8 warmup frames; 60 fps budget = `16.67 ms`):

| Platform / Device | Scenario | `build p50` | `raster p50` | `total p50 / p95` (`>16.67ms`) |
|---|---|---:|---:|---|
| **Android entry-level** (`SM A135F`, `android-arm`) | `500_path_cache_culled_1x` | `4.43 ms` | `12.34 ms` | `22.84 / 29.45 ms` (`65.3%`) |
| **Android entry-level** (`SM A135F`, `android-arm`) | `2000_path_cache_culled_1x` | `6.15 ms` | `8.18 ms` | `15.73 / 19.76 ms` (`31.9%`) |
| **iOS** (`iPhone`, Metal) | `500_path_cache_culled_1x` | `0.77 ms` | `0.87 ms` | `1.92 / 2.51 ms` (`0%`) |
| **iOS** (`iPhone`, Metal) | `2000_path_cache_culled_1x` | `1.33 ms` | `1.85 ms` | `3.83 / 4.41 ms` (`0%`) |
| **Web CanvasKit** (`Chrome 158`) | `500_path_cache_culled_1x` | — | — | `4.5 / 6.5 ms` (`2.17%`) |
| **Web SkWasm** (`Chrome 158`, without `COOP`/`COEP`) | `500_path_cache_culled_1x` | — | — | `4.0 / 6.0 ms` (`0%`) |

*(See [perf-cache.md](../spikes/perf-cache.md) and [sdk-and-web-renderer.md](../spikes/sdk-and-web-renderer.md) for full details.)*

## 3. T1.30 Path Cache Check

- **Run date:** 2026-12-02
- **Harness:** `example/lib/benchmark.dart`, Flutter `--profile`
- **Scene:** 500 elements; 4 seconds per phase; 8 warmup frames excluded
- **Phases:** cold cache (capacity 1) and warm cache (capacity 2,000)
- **Note:** Device models and Chrome version were not recorded. This synthetic repaint check is indicative, not a replacement for pan/zoom benchmarking.

| Platform | Phase | Samples | Build mean / p95 (ms) | Raster mean / p95 (ms) | Total mean / p95 (ms) | Total frames >16.67 ms |
|---|---|---:|---:|---:|---:|---:|
| Android | Cold | 44 | 47.874 / 55.569 | 7.221 / 10.593 | 56.599 / 69.881 | 44 (100%) |
| Android | Warm | 222 | 0.904 / 1.263 | 8.913 / 11.250 | 11.211 / 13.853 | 1 (0.45%) |
| iOS | Cold | 227 | 4.994 / 6.132 | 0.442 / 0.489 | 5.637 / 6.854 | 0 (0%) |
| iOS | Warm | 235 | 0.247 / 0.349 | 1.566 / 1.930 | 2.218 / 2.727 | 0 (0%) |
| Chrome | Cold | 224 | 5.388 / 6.201 | 1.018 / 1.199 | 6.876 / 8.000 | 2 (0.89%) |
| Chrome | Warm | 244 | 0.577 / 1.100 | 2.053 / 2.901 | 2.911 / 4.400 | 0 (0%) |

Mean total time decreased by 80.2% on Android, 60.7% on iOS, and 57.7% on Chrome. Warm raster time increased on all three platforms, so improvement came from lower build time. Android warm p95 stayed below the 16.67 ms frame budget; its maximum was 19.869 ms.

## 4. T1.40 `MiDrawViewer` 500-Element Baseline

- **Run date:** 2026-12-03
- **Harness:** `example/lib/benchmark_t140.dart` (`MiDrawViewer` + `MiDrawViewerController` + `ShapeCache(maxEntries: 2000)` + viewport culling), Flutter `--profile`
- **Scene:** 500 mixed elements (`rectangle`, `ellipse`, `diamond`, `arrow`, multi-point `line` in 25×20 grid); 8 warmup frames excluded; 90 animated pan/zoom frames (`zoom 0.85±0.30`)
- **Dart VM host (`run_vm_bench.dart`, macOS, Dart `3.14.0`):**
  - 500 elements (`30` visible): generate+encode `14.781 ms`, JSON decode `11.625 ms`, culling scan `p50 = 0.000 ms` / `p95 = 0.023 ms` (`0% >16.67 ms`)

| Platform / Device | `build p50 / p95 / max (ms)` | `raster p50 / p95 / max (ms)` | `total mean / p50 / p95 / max (ms)` | `total >16.67 ms` |
|---|---|---|---|---:|
| **Android entry-level** (`SM A135F`, `android-arm`) | `8.842 / 25.037 / 42.258` | `8.434 / 37.278 / 75.055` | `28.330 / 24.665 / 70.893 / 111.817` | `67 / 90` (`74.44%`) |
| **iOS** (`Badi’s iPhone`, Metal) | `2.228 / 4.462 / 5.196` | `0.547 / 1.336 / 1.573` | `3.519 / 3.196 / 6.120 / 6.837` | `0 / 90` (`0.0%`) |
| **Web CanvasKit** (`Chrome 158`) | `1.200 / 4.101 / 4.601` | `0.600 / 2.300 / 7.500` | `3.097 / 2.000 / 6.601 / 8.800` | `0 / 90` (`0.0%`) |

**Analysis:**
- **iOS & Chrome Web** stay well within the 60 fps (`16.67 ms`) budget across all 90 pan/zoom frames (`p95 = 6.12 ms` and `6.60 ms`, `0%` over budget).
- **Android (`SM A135F`, entry-level)** exceeds `16.67 ms` during continuous pan/zoom because the viewport sweeps into previously unseen grid cells (causing cold `ShapeCache` misses in `build`, `p95 = 25.037 ms`) combined with rasterization on entry-level `android-arm` GPU (`raster p95 = 37.278 ms`). Optimization on mid/low-end Android is tracked for `T2.33` / `T5.02`.

## 5. T2.33 `MiDrawCanvas` 500-Element Editor Benchmark

- **Run date:** 2026-12-11
- **Harness:** `example/lib/benchmark_t233.dart` (`MiDrawCanvas` + `MiDrawController` + `MiDrawConfig(showZoomControls: true)` + `ShapeCache(maxEntries: 2000)` + viewport culling), Flutter `--profile`
- **Scene:** 500 mixed elements (`rectangle`, `ellipse`, `diamond`, `arrow`, multi-point `line` in 25×20 grid); 8 warmup frames excluded; 90 animated pan/zoom frames (`zoom 0.85±0.30`)
- **Optimizations applied:**
  1. `ShapeCache.drawablesFor` caches `Drawable` metadata + `ui.Path` lists (fixing redundant `generateElementDrawables` calls on cache hits) and `ShapeCache.boundsFor` caches element bounds (with fast-path for unrotated shapes) and avoids LRU unlink/relink under capacity.
  2. `ScenePainter` dispatches directly to `ShapePainter.paintElement` / `LinearPainter.paintElement` / `FreeDrawPainter.paintElement` and listens to `viewportController` via `repaint` + `viewportProvider` (zero widget rebuilds during pan/zoom).
  3. `elementsInZOrder` uses an $O(N)$ zero-allocation fast-path when already sorted; `FreeDrawPainter` replaces `computeMetrics()` with `getBounds().isEmpty`; `paintDrawable` reuses a single `Paint` and caches parsed hex colors.

| Platform / Device | Phase | `build p50 / p95 / max (ms)` | `raster p50 / p95 / max (ms)` | `total mean / p50 / p95 / max (ms)` | `total >16.67 ms` |
|---|---|---:|---:|---|---:|
| **Android entry-level** (`SM A135F`, `android-arm`) | Cold sweep | `7.474 / 15.117 / 27.635` | `4.085 / 17.705 / 28.847` | `15.764 / 13.008 / 32.439 / 50.077` | `26 / 90` (`28.89%`) |
| **Android entry-level** (`SM A135F`, `android-arm`) | Warm sweep | `8.091 / 10.517 / 15.646` | `4.051 / 10.056 / 11.913` | `14.424 / 13.665 / 20.797 / 28.452` | `20 / 90` (`22.22%`) |
| **Web CanvasKit** (`Chrome 158`) | Cold sweep | `2.500 / 4.000 / 4.201` | `0.800 / 2.400 / 5.300` | `3.879 / 3.300 / 6.600 / 7.400` | `0 / 90` (`0.0%`) |
| **Web CanvasKit** (`Chrome 158`) | Warm sweep | `3.400 / 4.300 / 5.500` | `0.700 / 2.400 / 2.599` | `4.236 / 4.200 / 6.401 / 6.900` | `0 / 90` (`0.0%`) |

*(Note: Chrome Web ran prior to the final `z_order` / `boundsFor` / `paintDrawable` pass; Android `SM A135F` ran after all optimizations.)*

**Analysis (`NFR-01`):**
- On **entry-level Android (`SM A135F`)**, `total p50` dropped from `24.665 ms` (`T1.40`) to **`13.008 ms`** (cold) and **`13.665 ms`** (warm), with **`0%` of frames exceeding `16.67 ms` in `build` (`p95 = 10.517 ms`) and `raster` (`p95 = 10.056 ms`) during warm pan/zoom**.
- **Web CanvasKit** maintains `0%` over-budget across all 90 frames in both cold and warm sweeps (`p95 = 6.600 ms` / `6.401 ms`).

## 6. T5.02 `MiDrawCanvas` 2,000-Element Spatial Index Benchmark

- **Run date:** 2026-12-27
- **Harness:** `example/lib/benchmark_t502.dart` (`MiDrawCanvas` + `MiDrawController` + `MiDrawConfig(showZoomControls: true)` + `ShapeCache(maxEntries: 2000)` + `SceneRenderIndex` / `SpatialIndex`), Flutter `--profile`
- **Scene:** 2,000 mixed elements (`rectangle`, `ellipse`, `diamond`, `arrow`, multi-point `line` in 50×40 grid); 8 warmup frames excluded; 90 animated pan/zoom frames (`zoom 0.85±0.30`)
- **Optimizations applied:**
  1. Added pure-Dart `SpatialIndex` (`lib/src/core/geometry/spatial_index.dart`) — uniform 2D grid with `O(1)` monotonic stamp deduplication, ascending z-order output, overflow list for oversized elements, and zoomed-out fallback.
  2. Added `SceneRenderIndex` cached by `scene.elements` list identity inside `ShapeCache`, eliminating per-frame `getFramesById`, `elementsInZOrder`, and `boundsFor` scans across all 2,000 elements.
  3. Reused a single `Paint` instance inside `ScenePainter._paintLinkBadge`.
- **Dart VM host (`tool/benchmark/run_vm_bench.dart`, Windows, Dart `3.14.0`):**
  - 500 elements (`30` visible): linear scan `p50 = 0.002 ms` / `p95 = 0.065 ms`; `SpatialIndex` build `3.131 ms` (`301` cells), query `p50 = 0.047 ms` / `p95 = 0.084 ms` (`0% >16.67 ms`).
  - 2,000 elements (`108` visible): linear scan `p50 = 0.009 ms` / `p95 = 0.054 ms`; `SpatialIndex` build `1.855 ms` (`324` cells), query `p50 = 0.074 ms` / `p95 = 0.105 ms` (`0% >16.67 ms`).

| Platform / Device | Phase | `cacheEntries` | `build p50 / p95 / max (ms)` | `raster p50 / p95 / max (ms)` | `total mean / p50 / p95 / max (ms)` | `total >16.67 ms` |
|---|---|---:|---|---|---|---:|
| **Android** (`--profile`) | Cold sweep | `0` | `5.779 / 11.049 / 32.068` | `3.598 / 13.473 / 19.480` | `15.489 / 11.745 / 32.102 / 132.263` | `20 / 90` (`22.22%`) |
| **Android** (`--profile`) | Warm sweep | `40` | `5.903 / 7.963 / 11.992` | `3.778 / 6.393 / 8.773` | `11.547 / 11.183 / 14.811 / 17.393` | `1 / 90` (`1.11%`) |
| **Web** (`Microsoft Edge`) | Cold sweep | `56` | `6.600 / 7.701 / 8.600` | `1.000 / 1.301 / 2.401` | `8.032 / 8.000 / 9.500 / 10.500` | `0 / 90` (`0.0%`) |
| **Web** (`Microsoft Edge`) | Warm sweep | `56` | `6.100 / 8.300 / 8.799` | `0.899 / 1.200 / 1.500` | `7.495 / 7.400 / 9.801 / 10.399` | `0 / 90` (`0.0%`) |

**Analysis (`NFR-01`):**
- On **Android (`--profile`)**, the 2,000-element `MiDrawCanvas` warm sweep stays comfortably under the 60 fps (`16.67 ms`) budget with `build p95 = 7.963 ms` (`0%` over budget), `raster p95 = 6.393 ms` (`0%` over budget), and `total p50 = 11.183 ms` / `p95 = 14.811 ms` (`1 / 90`, `1.11%` over budget, `max = 17.393 ms`). The cold sweep hits `total p50 = 11.745 ms` (`20 / 90` over budget) due to first-time cache misses.
- On **Web (Edge)**, the 2,000-element `MiDrawCanvas` editor maintains **`0 / 90` (`0.0%`) frames over `16.67 ms`** in both cold (`p95 = 9.500 ms`, `max = 10.500 ms`) and warm (`p95 = 9.801 ms`, `max = 10.399 ms`) sweeps — comfortably within the 60 fps budget.
- On Dart VM, raw float array scanning is slightly faster than grid hashing for 2,000 simple rects (`0.009 ms` vs `0.074 ms`), but both are negligible (`< 0.5%` of a frame); the main runtime win in `ScenePainter` comes from caching `sortedElements`, `framesById`, and expanded `cullingBounds` per scene snapshot inside `SceneRenderIndex`.
