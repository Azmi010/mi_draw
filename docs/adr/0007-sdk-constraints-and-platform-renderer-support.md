# ADR-0007: Minimum Flutter/Dart SDK Constraints & Web/Platform Renderer Support

- **Status:** Accepted
- **Date:** 2026-11-27
- **Related Spike:** [sdk-and-web-renderer.md](../spikes/sdk-and-web-renderer.md)

## Context

The initial template `pubspec.yaml` paired `sdk: ^3.14.0` with a placeholder `flutter: ">=1.17.0"`, while Flutter's Web renderer has evolved toward CanvasKit and SkWasm. Task `T0.02` requires locking official SDK constraints and clarifying the platform & renderer support matrix.

## Decision

1. **`mi_draw` Package SDK Constraints (`pubspec.yaml`, applied in `T0.02`):**
   - Use the verified baseline as default:
     ```yaml
     environment:
       sdk: ^3.14.0
       flutter: ">=3.50.0"
     ```
   - `example/pubspec.yaml` follows `material_ui: 1.11.1`'s minimum (`sdk: ^3.13.0`, `flutter: ">=3.47.0"`) or aligns with `^3.14.0` / `">=3.50.0"`.
   - *(Optional evolution note:* the theoretical minimum floor for the core library without `material_ui` and without Dart `>=3.10` syntax is `sdk: ^3.8.0` / `flutter: ">=3.32.0"`, where `flutter_lints: ^6.0.0` and stable `--wasm` are available; lowering the floor should only happen if a CI matrix is added for that version.)
2. **Web Renderer Support (`Flutter 3.50.0`):**
   - **Officially supported:** **CanvasKit (`dart2js`, default)** and **SkWasm (`dart2wasm`, `--wasm`)** with automatic fallback to CanvasKit on browsers without WasmGC.
   - **Unsupported:** HTML renderer (removed from `flutter build web` in Flutter `3.50.0` and incompatible with `Path`/`ImageFilter`/`toImage` parity).
   - **`COOP`/`COEP` Independence:** `mi_draw` must run fully on CanvasKit and single-threaded SkWasm without requiring host apps to set `Cross-Origin-Opener-Policy` / `Cross-Origin-Embedder-Policy` headers; those headers are optional for host apps seeking multi-threaded acceleration (measured reducing PNG export from `107 ms`/`169 ms` down to `14 ms`).
3. **Official Platform Matrix:**
   - **Primary (Tier-1, tested every release):** **Android** (Impeller/Skia), **iOS** (Impeller Metal), and **Web** (CanvasKit & SkWasm).
   - **Best-effort:** **Desktop** (`macOS`, `Windows`, `Linux`).

## Rationale

- `flutter: ">=1.17.0"` in the template is inconsistent with `sdk: ^3.14.0` and would theoretically allow older Flutter versions that still used the HTML renderer.
- `Chrome 158.0.8127.36` testing showed 0 console/page errors, PRNG parity `maxDiff: 0`, and `< 6.5 ms` frame times (`2000_culled_1x`) on both CanvasKit and SkWasm.

## Consequences

- `README.md` must document Flutter Web support specifically for CanvasKit / SkWasm and note optional `COOP`/`COEP` behavior for host apps.
- `core/` code must remain compatible with both Dart Web runtimes (`dart2js` and `dart2wasm`).
