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

## 3. Upcoming Milestone Targets

- **`T1.40` (M1 / v0.1):** Benchmark 500 elements using actual `MiDrawCanvas` + `ShapeCache` + culling (`FlutterFrameProbe`).
- **`T2.33` (M2 / v0.2):** Benchmark and optimize the editor to meet NFR-01 (`<= 16.67 ms`/frame on mid-range devices).
- **`T5.02` (M5 / v1.0):** Spatial index optimization for 2,000-element scenes.
