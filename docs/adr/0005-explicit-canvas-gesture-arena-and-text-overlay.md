# ADR-0005: Explicit `OneSequenceGestureRecognizer` Arena & `EditableText` Overlay Sync

- **Status:** Accepted
- **Date:** 2026-11-27
- **Related Spikes:** [gesture-arena.md](../spikes/gesture-arena.md), [text-editor.md](../spikes/text-editor.md)

## Context

Cross-platform drawing canvases suffer from severe gesture conflicts (stray strokes before a 2nd finger lands during pinch, 2→1 finger transitions snapping back to drawing, gesture theft by parent `Scrollable` widgets, and desktop vs. web trackpad differences) as well as text editor synchronization challenges (`EditableText` with zoom, rotation, internal scrolling, `autoResize`, and soft keyboards).

## Decision

### A. Gesture Arena Architecture (`lib/src/editor/`, `T1.34`, `T2.03`)
1. **Single custom `OneSequenceGestureRecognizer` (`MiDrawGestureRecognizer`)** inside `RawGestureDetector`, rather than composing nested `GestureDetector`s (`Scale`/`Pan`/`DoubleTap`).
2. **Touch Pinch Disambiguation Buffer:** For `PointerDeviceKind.touch`, buffer the first finger's samples for `pinchGraceMs = 55 ms` or until displacement reaches `drawCommitSlop = 22 dp`:
   - If a second finger lands within that window, discard the buffer (**0 stray strokes**) and enter pinch/pan navigation mode.
   - If no second finger lands before the threshold, retroactively commit all buffered samples (**stroke start is never clipped**).
3. **2→1 Navigation Lock (`_navigationLockedUntilAllUp`):** Once in pinch/pan mode, lifting one finger continues 1-finger pan and never switches back to drawing until all pointers are lifted.
4. **Zero-Delay Fast-Path & Desktop/Web Navigation Controls:**
   - `mouse` (`kPrimaryButton`) and `stylus`/`invertedStylus` start actions immediately (`0 ms` buffer).
   - Mouse navigation: middle button (`kMiddleMouseButton`), `Space + Drag`, and `PointerScrollEvent` (pan vs. `Ctrl`/`Cmd` + scroll for zoom).
   - Dual trackpad support: `addAllowedPointerPanZoom` (`PointerPanZoom*` on native desktop) **and** `Listener.onPointerSignal` (`PointerScrollEvent`/`PointerScaleEvent` on Flutter Web).
5. **Hybrid Palm Rejection & Clock Injection:** Combine a high `radiusMajor` threshold (`>= 25–30 dp`) with a stylus activity cooldown (`350 ms`); inject a monotonic clock provider so timing-window logic is deterministic in `flutter test`.
6. **Passive Double-Tap:** Detect double-taps from pointer-up timestamps (instead of `DoubleTapGestureRecognizer`) so single strokes incur no `300 ms` startup delay.

### B. Text Editor Overlay Architecture (`lib/src/editor/`, `T2.17`–`T2.19`)
1. **`Matrix4` Transform (`translate -> scale(zoom) -> rotateZ(angle)`):** Lay out `EditableText` in `1.0x` scene coordinate space and transform via `Matrix4` so line wrapping matches canvas `TextPainter` 1:1 at every zoom level (`cursorWidth` scaled inversely by `zoom`).
2. **Vertical Sync Without Scroll Drift:** Use `StrutStyle.disabled`, `TextLeadingDistribution.even`, `NeverScrollableScrollPhysics()`, analytic height `lineCount * fontSize * lineHeight`, and `minHeight: boxHeight + 2.0`.
3. **Dual Keyboard Avoidance & Pan Recovery:** Trigger keyboard avoidance from **both** `MediaQuery.viewInsetsOf(context).bottom > 0` **and** `LayoutBuilder` height shrinkage (since `Scaffold(resizeToAvoidBottomInset: true)` consumes `viewInsets`), clamp `screenAabb.top >= topMargin`, and restore `_preKeyboardPan` when the keyboard closes.
4. **`autoResize` Anchoring & IME `composing` Safety:** When `autoResize` changes `width`, shift `x` simultaneously for `textAlign.center` (`-deltaW / 2`) and `textAlign.right` (`-deltaW`). Never mutate `TextEditingController.value` synchronously inside `onChanged` so IME `composing` ranges (CJK) remain intact.

## Rationale

- On physical iPhone and Android (`SM A135F`) testing, `pinchGraceMs = 55 ms` prevented `38/38` (100%) stray stroke leaks during natural pinch gestures (`max Δt = 45 ms`), `0` gesture thefts by parent `Scrollable`s, and `0` internal scroll drift in the text overlay.

## Consequences

- Active stylus testing (Apple Pencil / S-Pen), hardware CJK IME testing (Pinyin/Kana/Hangul), and canvas behavior inside `CupertinoPageRoute` are mandatory items on the M2 real-device checklist (`T2.06`, `T2.19`, `T2.32`).
