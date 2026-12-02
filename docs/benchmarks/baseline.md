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

## 4. Upcoming Milestone Targets

- **`T1.40` (M1 / v0.1):** Benchmark 500 elements using actual `MiDrawCanvas` + `ShapeCache` + culling (`FlutterFrameProbe`).
- **`T2.33` (M2 / v0.2):** Benchmark and optimize the editor to meet NFR-01 (`<= 16.67 ms`/frame on mid-range devices).
- **`T5.02` (M5 / v1.0):** Spatial index optimization for 2,000-element scenes.
