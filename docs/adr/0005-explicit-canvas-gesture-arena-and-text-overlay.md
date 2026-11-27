# ADR-0005: Explicit `OneSequenceGestureRecognizer` Arena & Sinkronisasi Overlay `EditableText`

- **Status:** Accepted
- **Tanggal:** 2026-11-27
- **Spike Terkait:** [gesture-arena.md](../spikes/gesture-arena.md), [text-editor.md](../spikes/text-editor.md)

## Konteks

Kanvas gambar lintas platform mengalami bentrok gesture berat (goresan liar sebelum jari ke-2 menyentuh saat pinch, transisi 2→1 jari kembali menggambar, pencurian gesture oleh `Scrollable` induk, serta perbedaan trackpad desktop vs web) dan tantangan sinkronisasi editor teks (`EditableText` dengan zoom, rotasi, scroll internal, `autoResize`, dan soft keyboard).

## Keputusan

### A. Arsitektur Gesture Arena (`lib/src/editor/`, `T1.34`, `T2.03`)
1. **Satu `OneSequenceGestureRecognizer` kustom (`MiDrawGestureRecognizer`)** di dalam `RawGestureDetector`, bukan komposisi nested `GestureDetector` (`Scale`/`Pan`/`DoubleTap`).
2. **Buffer Disambiguasi Pinch Touch:** Untuk input `PointerDeviceKind.touch`, buffer sampel jari pertama selama `pinchGraceMs = 55 ms` atau sampai perpindahan mencapai `drawCommitSlop = 22 dp`:
   - Jika jari kedua turun dalam jendela tersebut, buang buffer (**0 goresan nyasar**) dan masuk ke mode navigasi pinch/pan.
   - Jika tidak ada jari kedua hingga ambang tercapai, commit seluruh sampel buffer secara retroaktif (**awal goresan tidak terpotong**).
3. **Kunci Navigasi 2→1 (`_navigationLockedUntilAllUp`):** Setelah masuk mode pinch/pan, mengangkat satu jari tetap melanjutkan 1-finger pan dan tidak pernah beralih menjadi menggambar sampai semua pointer terangkat.
4. **Zero-Delay Fast-Path & Kontrol Navigasi Desktop/Web:**
   - `mouse` (`kPrimaryButton`) dan `stylus`/`invertedStylus` langsung memulai aksi (`0 ms` buffer).
   - Navigasi mouse: tombol tengah (`kMiddleMouseButton`), `Space + Drag`, serta `PointerScrollEvent` (pan vs `Ctrl`/`Cmd` + scroll untuk zoom).
   - Dukungan trackpad ganda: `addAllowedPointerPanZoom` (`PointerPanZoom*` untuk desktop native) **dan** `Listener.onPointerSignal` (`PointerScrollEvent`/`PointerScaleEvent` untuk Flutter Web).
5. **Hybrid Palm Rejection & Clock Injection:** Kombinasikan ambang `radiusMajor` tinggi (`>= 25–30 dp`) dengan cooldown aktivitas stylus (`350 ms`); injeksikan penyedia waktu monotonik agar logika jendela waktu deterministik dalam `flutter test`.
6. **Double-tap Pasif:** Deteksi double-tap dari timestamp pointer-up (bukan `DoubleTapGestureRecognizer`) sehingga tidak ada delay `300 ms` saat memulai goresan tunggal.

### B. Arsitektur Overlay Editor Teks (`lib/src/editor/`, `T2.17`–`T2.19`)
1. **Transformasi `Matrix4` (`translate -> scale(zoom) -> rotateZ(angle)`):** `EditableText` di-layout pada ruang koordinat scene `1.0x` lalu ditransformasikan dengan `Matrix4` agar baris wrap identik 1:1 dengan `TextPainter` kanvas di semua level zoom (`cursorWidth` dikompensasi terhadap `zoom`).
2. **Sinkronisasi Vertikal Tanpa Scroll Drift:** Gunakan `StrutStyle.disabled`, `TextLeadingDistribution.even`, `NeverScrollableScrollPhysics()`, tinggi analitik `lineCount * fontSize * lineHeight`, dan `minHeight: boxHeight + 2.0`.
3. **Keyboard Avoidance Ganda & Pulih Pan:** Pemicu keyboard avoidance memantau **keduanya** `MediaQuery.viewInsetsOf(context).bottom > 0` **dan** penyusutan tinggi `LayoutBuilder` (karena `Scaffold(resizeToAvoidBottomInset: true)` menghabiskan `viewInsets`), meng-clamp `screenAabb.top >= topMargin`, dan memulihkan `_preKeyboardPan` setelah keyboard tutup.
4. **Anchor `autoResize` & Keamanan IME `composing`:** Saat `autoResize` mengubah `width`, geser `x` secara bersamaan untuk `textAlign.center` (`-deltaW / 2`) dan `textAlign.right` (`-deltaW`). Jangan memodifikasi `TextEditingController.value` secara sinkron di dalam `onChanged` agar range `composing` IME (CJK) tetap utuh.

## Alasan

- Pada pengujian fisik iPhone dan Android (`SM A135F`), `pinchGraceMs = 55 ms` mencegah `38/38` (100%) bocornya goresan saat pinch alami (`max Δt = 45 ms`), `0` kali dicuri oleh `Scrollable` induk, dan `0` scroll drift internal pada overlay teks.

## Konsekuensi

- Uji fisik stylus aktif (Apple Pencil / S-Pen) serta uji hardware IME CJK (Pinyin/Kana/Hangul) dan kanvas di dalam `CupertinoPageRoute` menjadi bagian wajib dari checklist perangkat nyata di M2 (`T2.06`, `T2.19`, `T2.32`).
