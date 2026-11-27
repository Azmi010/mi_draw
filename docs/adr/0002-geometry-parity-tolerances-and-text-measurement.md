# ADR-0002: Toleransi Kesamaan Geometri, Boundary Rounding SVG, & Strategi Pengukuran Teks

- **Status:** Accepted
- **Tanggal:** 2026-11-27
- **Spike Terkait:** [rough-part1.md](../spikes/rough-part1.md), [rough-part2.md](../spikes/rough-part2.md), [perfect-freehand.md](../spikes/perfect-freehand.md), [text-measurement.md](../spikes/text-measurement.md), [binding-elbow.md](../spikes/binding-elbow.md)

## Konteks

`PRD.md` menetapkan bahwa `mi_draw` mengejar **geometri identik dalam toleransi kecil**, bukan kesamaan piksel. Fase 0 perlu mengkuantifikasi toleransi realistis untuk setiap jenis geometri serta menentukan bagaimana perbedaan shaping/pengukuran teks antara browser Canvas2D dan Flutter `TextPainter` ditangani.

## Keputusan

1. **Matriks Toleransi Geometri Resmi (vs Oracle `@excalidraw/excalidraw@0.18.1`):**
   - **PRNG (`RoughRandom.next()`):** `0.0` (exact match pada Dart VM, `dart2js`, `dart2wasm`).
   - **Op perintah Rough.js (`line`, `linearPath`, `curve`, `rectangle`, `ellipse`, `diamond`, fill `hachure`/`cross-hatch`/`zigzag`/`solid`):** toleransi CI `<= 1e-6 px` (terobservasi `<= 2.84e-14 px` dari selisih urutan IEEE-754 V8 vs Dart).
   - **Outline `perfect-freehand`:** toleransi CI `<= 1e-6 px` (terobservasi `<= 2.84e-14 px`).
   - **Binding & Elbow Arrow:** toleransi `<= 1e-6 px` untuk koordinat/heading/routing A*, dan `<= 1e-2 px` khusus solver numerik kurva bezier / ellipse rotated.
   - **Pembulatan SVG:** Pertahankan koordinat unrounded di `core/` dan `CustomPainter`; terapkan pembulatan 2 desimal (`TO_FIXED_PRECISION`) hanya saat serialisasi string path SVG (`T1.36`).
2. **Strategi Teks — Simpan & Percayai Nilai Tersimpan saat Load:**
   - Saat memuat `.excalidraw` dan merender di mode viewer (`v0.1+`), **selalu gunakan `element.width` dan `element.height` yang tersimpan di JSON** (kecuali korup/`0` pada file rusak); **jangan ukur ulang otomatis saat membuka scene**.
   - Hitung tinggi teks secara analitik: `lineCount * fontSize * lineHeight`, dan gambar per baris pada offset eksplisit `i * (fontSize * lineHeight)`.
   - **Dilarang memakai `StrutStyle(forceStrutHeight: true)`** pada `TextPainter` maupun `EditableText` (spike `S0.7` menemukan error hingga `12.0 px` pada `Comic Shanns Mono`). Gunakan `TextStyle(height: lineHeight)` / `StrutStyle.disabled` + `TextLeadingDistribution.even`.
   - Untuk `Nunito` (`fontFamily == 6`), wajib gunakan `FontWeight.w500` sesuai konfigurasi Excalidraw `v0.18.1`.
   - Pengukuran ulang teks di editor (`v0.2+`) **hanya** berjalan ketika user aktif mengedit teks, mengubah `fontSize`/`fontFamily`/`lineHeight`, atau mengubah ukuran container (`v0.3`).
3. **Toleransi Teks & Pengecualian:**
   - Tinggi analitik (`lineCount * fontSize * lineHeight`): `0.0 px` (raw `TextPainter.height`: `<= 0.5 px`/baris karena integer pixel rounding Skia).
   - Lebar teks Latin untuk **3 font TTF yang dibundel** (`Nunito w500`, `Lilita One`, `Comic Shanns Mono`): `<= 0.5 px` / `<= 0.5%` (terobservasi `<= 0.051 px` di Android, iOS, Web, macOS).
   - **Dikecualikan dari kesamaan lebar piksel:** teks dengan font tidak dibundel (`Excalifont`, `Virgil`, `Helvetica`, `Cascadia`, `Liberation Sans`), teks CJK (`Xiaolai SC`), dan Emoji (`Segoe UI Emoji`).

## Alasan

- Mengukur ulang seluruh elemen teks saat membuka file akan menggeser posisi anchor panah terikat, teks di dalam container, dan titik wrap khususnya saat font fallback OS dipakai (`3.6%–58.5%` selisih terukur di `S0.7`).
- Menahan pembulatan 2-desimal hanya di serializer SVG menjaga akurasi path `Canvas` tetap sub-piksel sekaligus cocok dengan output SVG oracle.

## Konsekuensi

- Golden test geometri (`T0.07`, `T1.39`, `T3.18`) menggunakan ambang ketat (`1e-6 px`, `1e-2 px` untuk solver iteratif), sedangkan golden test teks memvalidasi tinggi analitik + lebar TTF terbundel dan mengecualikan teks fallback/CJK/Emoji.
- README v0.1 (`T1.42`) mendokumentasikan secara eksplisit bahwa font yang tidak dibundel dirender dengan fallback sambil menjaga dimensi tersimpan.
