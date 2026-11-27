# Spike S0.10: Gesture Arena Prototype (Touch, Stylus, Mouse & Pinch-Zoom)

- **Status:** Completed
- **Date:** 2026-11-27
- **Goal:** Prototype an explicit Flutter `GestureArena` router for touch, stylus, mouse, trackpad, and pinch-zoom, catalog all observed gesture conflicts across real mobile/web hardware and widget tests, and lock the router design for `M1` (`T1.34`) and `M2` (`T2.03`–`T2.07`).

---

## 1. Prototype & Test Setup

- **Prototype (`spikes/s10_gesture/canvas_gesture_router.dart`, `spikes/s10_gesture/gesture_probe_app.dart`):**
  - Single custom `CanvasGestureRecognizer extends OneSequenceGestureRecognizer` inside `RawGestureDetector`, wrapped by `Focus` + `MouseRegion` + `Listener` (for `PointerHoverEvent`, `PointerScrollEvent`, `PointerScaleEvent`, and `Space` / `Ctrl` / `Cmd` modifiers).
  - Supports toggling live between **`naive`** (baseline bug demo: immediate draw on down, passive arena, 2→1 finger fallback) and **`explicitArena`** (buffered pinch grace window, retroactive stroke commit, 2→1 navigation lock, stylus fast-path, palm rejection, explicit arena win over parent `Scrollable`).
- **Automated Widget Tests (`spikes/s10_gesture/gesture_arena_test.dart`):** `7/7` tests passing covering synthetic pinch, 2→1 release, grace buffer retro-commit, stylus + palm rejection, mouse buttons/scroll/Ctrl+scroll, trackpad `PointerPanZoom*`, and `SingleChildScrollView` arena competition.
- **Real-Device Telemetry (`spikes/s10_gesture/run_probe.mjs`):**
  - **iOS:** `Badi’s iPhone` (`iOS 27.0.1`), `spikes/s10_gesture/results_ios.json`
  - **Android:** `SM A135F` (`Android 14 / API 34`), `spikes/s10_gesture/results_android.json`
  - **Web:** `Google Chrome 158.0.8127.36` on macOS, `spikes/s10_gesture/results_web.json`

---

## 2. Observed Conflicts & Device Results

### 2.1 Conflict Matrix (Naive Baseline vs Explicit Arena)

| Conflict | Naive Baseline (Observed) | Explicit Arena (Observed) | Device / Test Evidence |
|---|---|---|---|
| **C1: Accidental dot/stroke before 2nd finger lands** | **Leaked `7/7` pinches** (`3` iOS at `1–13 ms`, `4` Android at `5–29 ms`) | **`0` leaks across `38` pinches** (`23/23` prevented iOS, `15/15` prevented Android) | `results_ios.json`, `results_android.json` |
| **C2: 2→1 finger lift transitions back into draw** | **Leaked `7/7` releases** (`3` iOS, `4` Android) | **`0` leaks**; remaining finger continues panning until all pointers lift | `results_ios.json`, `results_android.json` |
| **C3: Ancestor `Scrollable` steals vertical canvas drag** | **Stolen `10×`** (`6` iOS, `4` Android `arena_rejected`) | **`0` steals**; explicit `resolvePointer(accepted)` claims arena | `results_ios.json`, `results_android.json`, widget test |
| **C4: `DoubleTapGestureRecognizer` down-delay** | Delays every single stroke by `kDoubleTapTimeout` (`300 ms`) | **Zero delay** via passive post-up tap timestamp check (`<= 300 ms`, `<= 24 dp`) | `canvas_gesture_router.dart` |
| **C5: Trackpad pinch/pan divergence (Desktop vs Web)** | Missing `PointerPanZoom*` breaks native desktop trackpad; Web emits `PointerScrollEvent`/`PointerScaleEvent` | Handled both `addAllowedPointerPanZoom` (desktop) & `onPointerSignal` (Web `46` wheel/zoom events) | `results_web.json`, widget test |
| **C6: OS horizontal edge back-swipe (`< 24 dp`)** | Risk of `PointerCancelEvent` when embedded in `CupertinoPageRoute` or Android gesture-nav | `5` edge-zone starts (`x = 5.7–10.3 dp`) had `0` cancels at root `Scaffold`; rollback-on-cancel implemented | `results_ios.json`, `results_android.json` |
| **C7: Touch `radiusMajor` variance for palm rejection** | Single small radius threshold unreliable across drivers | iPhone max `radiusMajor = 16.11 px` vs Android `SM A135F` `3.20 px` (`5×` difference) | `results_ios.json`, `results_android.json` |

### 2.2 Empirical Two-Finger Pinch Timing (`45` Natural Pinches)

| Device | Pinch Samples (`n`) | `p50` Δt | `p95` Δt | `max` Δt | Prevented in Explicit Mode (`grace = 55 ms`) |
|---|---:|---:|---:|---:|---:|
| **iPhone (`iOS 27.0.1`)** | `26` | `13 ms` | `15 ms` | `45 ms` | `23 / 23` (`100%`) |
| **SM A135F (`Android 14`)** | `19` | `8 ms` | `32 ms` | `38 ms` | `15 / 15` (`100%`) |
| **Combined** | `45` | — | — | `45 ms` | `38 / 38` (`100%`) |

*(Note: `3` iOS + `4` Android pinches in the total `45` were intentionally run in `naive` mode to reproduce leaks.)*

---

## 3. Architecture Decisions for `M1` & `M2`

1. **Single custom `OneSequenceGestureRecognizer` (`MiDrawGestureRecognizer`) instead of nested `GestureDetector`s:**
   - Avoids internal `ScaleGestureRecognizer` vs `PanGestureRecognizer` vs `DoubleTapGestureRecognizer` arena fighting and guarantees clean ownership over ancestor `Scrollable` / `PageView` / `TabBarView` widgets.
2. **Touch Disambiguation Buffer (`pinchGraceMs = 55 ms`, `drawCommitSlop = 22 dp`):**
   - Buffer Finger #1 samples for up to `55 ms` (or until movement reaches `22 dp`).
   - If Finger #2 arrives within the window, discard the buffer (**zero stray stroke**) and enter `pinchZoomPan`.
   - Otherwise, retroactively commit all buffered samples (**zero lost stroke start**).
   - Provide `55 ms` as the default (covers `100%` of observed `45` natural mobile pinches up to `45 ms` max with `10 ms` margin).
3. **Navigation Lock Until All Pointers Lift (`2→1` rule):**
   - Once a gesture enters `pinchZoomPan`, keep `_navigationLockedUntilAllUp = true` until `activePointers.isEmpty`. Lifting one finger smoothly continues 1-finger panning and never transitions into drawing.
4. **Zero-Delay Paths for Mouse & Stylus:**
   - `PointerDeviceKind.mouse` (`kPrimaryButton`) and `PointerDeviceKind.stylus` / `invertedStylus` bypass the `55 ms` grace window completely (`0 ms` commit).
   - Mouse navigation: `kMiddleMouseButton`, `Space + Drag`, and `PointerScrollEvent` (plain = pan, `Ctrl`/`Cmd` + scroll = focal zoom).
5. **Cross-Platform Trackpad Support:**
   - Implement **both** `addAllowedPointerPanZoom` (`PointerPanZoomStart/Update/End` for native macOS/Windows/Linux desktop) **and** `Listener.onPointerSignal` (`PointerScrollEvent` + `PointerScaleEvent` for Flutter Web Chrome).
6. **Hybrid Palm Rejection Policy:**
   - Because finger `radiusMajor` differs widely across hardware (`3.2 px` Android vs `16.1 px` iOS), combine a high contact-area ceiling (`radiusMajor >= 25–30 dp`) with **stylus-activity cooldown** (`activeStylusDown || age <= 350 ms`) rather than relying on `radiusMajor` alone.
7. **Deterministic Clock Injection:**
   - Inject an optional monotonic timestamp provider into the gesture controller (rather than raw `Stopwatch` alone) so time-windowed logic (`pinchGraceMs`, `palmStylusCooldownMs`, passive double-tap) stays 100% deterministic in `flutter test`.

---

## 4. Remaining Risks & M2 Follow-Ups

- **Physical Stylus Hardware Not Yet Tested:** `stylusStrokeCount` was `0` on the tested phone/browser set; real Apple Pencil / S-Pen pressure curves, tilt, and palm rejection need physical tablet verification in `M2` (`T2.06`, `T2.32`).
- **Canvas Inside `CupertinoPageRoute` / Edge-Swipe Routes:** While root-level edge touches (`x = 5.7–10.3 dp`) succeeded without cancellation, embedding `MiDrawCanvas` inside an iOS swipe-back route (`CupertinoPageRoute`) or Android predictive-back zone requires verifying `PointerCancelEvent` cleanup and optional edge-margin guidance in `T2.03` / `T2.32`.
- **Native macOS Desktop Trackpad (`PointerPanZoom*`):** Tested via Flutter widget tests; perform a quick smoke check on native macOS desktop alongside `T1.34`.
