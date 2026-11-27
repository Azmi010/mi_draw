# Spike S0.11: Text Editor Overlay (`EditableText` with Zoom, Rotation & IME)

- **Status:** Completed
- **Date:** 2026-11-27
- **Goal:** Prototype an inline `EditableText` canvas overlay synchronized with scene position, zoom, rotation (`angle`), `autoResize`/wrap, alignment, and soft keyboard/IME input, and catalog all issues to address in `M2` (`T2.17`–`T2.19`).

---

## 1. Prototype & Test Setup

- **Prototype (`spikes/s11_text_editor/`):**
  - `text_overlay_controller.dart` — Text element model (`x`, `y`, `width`, `height`, `angle`, `fontSize`, `lineHeight`, `textAlign`, `autoResize`), analytical measurement matching `S0.7` (`lineCount * fontSize * lineHeight`), center/right anchor preservation during `autoResize`, rotated hit-testing, and keyboard-avoidance viewport shifting.
  - `text_overlay_widget.dart` — `TextOverlayCanvas` mounting `EditableText` inside a `Matrix4` transform (`translate(pan) -> scale(zoom) -> rotateZ(angle)` around element center) with `StrutStyle.disabled`, `TextLeadingDistribution.even`, `NeverScrollableScrollPhysics()`, and `minHeight: boxHeight + 2.0` to prevent internal scroll drift.
  - `text_probe_app.dart` & `run_probe.mjs` — Interactive device probe.
- **Automated Widget Tests (`spikes/s11_text_editor/text_overlay_test.dart`):** `6/6` tests passing (rotated + zoomed overlay alignment with bundled `Nunito[wght].ttf`, center-anchored multiline `autoResize` with `0` scroll drift, active IME `composing` range preservation with CJK input, fractional zoom wrap invariance, `viewInsets.bottom` keyboard avoidance, and `Escape` / outside-tap commit & empty-element discard).
- **Real-Device Runs:**
  - **Android:** `SM A135F` (`Android 14 / API 34`), `spikes/s11_text_editor/results_android.json`
  - **iOS:** `Badi’s iPhone` (`iOS 27.0.1`), `spikes/s11_text_editor/results_ios.json`
  - **Web:** `Google Chrome 158.0.8127.36` on macOS, `spikes/s11_text_editor/results_web.json`

---

## 2. Observed Device Results

| Metric | Android (`SM A135F`) | iOS (`iPhone`) | Chrome Web (`macOS`) | Notes |
|---|---:|---:|---:|---|
| **Edit sessions started / committed** | `5` / `4` | `4` / `3` | `4` / `4` | Normal, `-20°` rotated, `200px` wrapped, and bottom elements edited cleanly |
| **Internal `EditableText` scroll drift** | `0` (`0.0 px`) | `0` (`0.0 px`) | `0` (`0.0 px`) | Verified across multiline & `6–7` line wrapped text (`162–189 px` tall) |
| **Multiline + Emoji UTF-16 handling** | `"Kalimantan pulau \n👻😑🤲"` | `"bahasa indonesia \n😘☺️"` | `32`–`106` chars | No crash or cursor corruption across surrogate-pair emoji |
| **Keyboard avoidance pans (`KB Pan`)** | `3` (`pan.dy = -134.3 px`) | `10` (`pan.dy = -248.8 px`) | `0` (desktop) | Triggered via `LayoutBuilder` height shrink (`viewInsets.bottom == 0` inside `Scaffold`) |
| **Active IME `composing` events** | `0` *(Latin tap typing)* | `0` *(Latin tap typing)* | `0` *(Latin desktop)* | Simulated CJK `composing` range tested in widget test; real CJK IME deferred to `T2.19` |

---

## 3. Catalog of Issues Found & Mitigations for `M2` (`T2.17`–`T2.19`)

1. **`Scaffold(resizeToAvoidBottomInset: true)` hides `MediaQuery.viewInsets.bottom`:**
   - **Observed:** On both Android (`viewportHeight` dropped to `277.1 px`) and iOS (`195–294.1 px`), `MediaQuery.viewInsetsOf(context).bottom` inside `TextOverlayCanvas` reported **`0`** because `Scaffold` already consumed the keyboard inset by shrinking `body`.
   - **Mitigation (`T2.17`):** Trigger keyboard avoidance on **both** `viewInsets.bottom > 0` **and** `LayoutBuilder` viewport height shrinkage (`nextHeight < prevHeight - 20`).

2. **Permanent `pan.dy` shift & tall-box top-clipping during keyboard avoidance:**
   - **Observed:** Repeated `keyboard_avoidance_pan` calls (`3×` on Android, `10×` on iOS) shifted `pan.dy` permanently (`-134.3 px` / `-248.8 px`) even after committing the edit. Also, if a tall wrapped element exceeds `safeBottom`, pushing its bottom above the keyboard pushes its top edge above the AppBar.
   - **Mitigation (`T2.17`):** Clamp shift so `screenAabb.top >= topMargin`, and save `_preKeyboardPan` on edit start to restore smoothly when the keyboard closes (unless the user manually panned during editing).

3. **Zoom scaling trade-off (`Matrix4` vs `ScaledFontSize`):**
   - **Finding:** `OverlayScaleMode.matrixTransform` lays out `EditableText` at `1.0x` scene space and scales via `Matrix4`, guaranteeing **zero line-wrap reflow mismatch** against the canvas `TextPainter` across arbitrary zoom levels (`0.37x`–`2.5x`).
   - **Side effect:** `Matrix4.scale(zoom)` also scales caret thickness (`2.0 px * zoom`) and selection handles proportionally.
   - **Mitigation (`T2.17`):** Keep `Matrix4` transform for 1:1 wrap parity, compensate `cursorWidth: 2.0 / zoom` (clamped), and customize/disable oversized scaled handles when zoomed far out/in.

4. **Internal 1 px `EditableText` scroll drift on multiline edits:**
   - **Finding:** Without explicit physics and slack, `EditableText` can scroll vertically by `1–3 px` when `TextPainter` integer pixel rounding differs slightly from `lineCount * fontSize * lineHeight`.
   - **Mitigation (`T2.17`):** Enforce `scrollPhysics: NeverScrollableScrollPhysics()`, `StrutStyle.disabled`, `TextLeadingDistribution.even`, analytical height `lineCount * fontSize * lineHeight`, and `minHeight: boxHeight + 2.0`. Confirmed **`0` scroll events** across Android, iOS, and Web.

5. **Center/Right alignment horizontal jump during `autoResize`:**
   - **Finding:** Expanding `width` from the left shifts `center`- and `right`-aligned text horizontally on every keystroke.
   - **Mitigation (`T2.18`):** Adjust `x` simultaneously (`x -= deltaW / 2` for `center`, `x -= deltaW` for `right`) on every `autoResize` update (verified on `t_rotated` iOS: `x` shifted from `60.0` to `3.27` as `width` grew to `309.8`, keeping center fixed).

6. **IME `composing` range safety & remaining hardware CJK gap:**
   - **Finding:** Rewriting `TextEditingController.value` inside an `onChanged` listener breaks active IME composition (`TextRange composing`). Leaving `TextEditingValue` untouched and measuring `value.text` directly preserved simulated CJK `composing` ranges cleanly.
   - **Remaining gap (`T2.19`):** All real-device runs used Latin Indonesian + UTF-16 surrogate emoji; physical **CJK IME** (Pinyin, Japanese Kana, Korean Hangul) and rotated selection toolbar/Web DOM `<textarea>` alignment remain in the `T2.19` device test checklist.
