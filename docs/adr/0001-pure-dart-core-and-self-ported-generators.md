# ADR-0001: Pure-Dart `core/`, Acuan Excalidraw `v0.18.1`, & Self-Port Generator Sketsa

- **Status:** Accepted
- **Tanggal:** 2026-11-27
- **Spike Terkait:** [porting-map.md](../spikes/porting-map.md), [rough-part1.md](../spikes/rough-part1.md), [rough-part2.md](../spikes/rough-part2.md), [perfect-freehand.md](../spikes/perfect-freehand.md), [binding-elbow.md](../spikes/binding-elbow.md)

## Konteks

`mi_draw` mensyaratkan kompatibilitas tinggi dengan format dan geometri Excalidraw sekaligus menjaga folder `lib/src/core/` bebas dari `package:flutter` dan `dart:ui` (`PRD.md`, `T0.04`). Di sisi lain, Excalidraw bergantung pada `roughjs` dan `perfect-freehand` yang juga memiliki port tidak resmi di `pub.dev` (`rough_flutter`, `perfect_freehand`).

## Keputusan

1. **Pin versi acuan Excalidraw pada `@excalidraw/excalidraw@0.18.1`** (tag `v0.18.1`, commit `a2ec2889babf7d2295469c6d90ebe77fae57df84`, skema dokumen `VERSIONS.excalidraw = 2`, skema library `VERSIONS.excalidrawLibrary = 2`), dengan oracle harness Node (`esbuild` + Chrome `puppeteer-core` di `tool/oracle/`).
2. **Satu package `mi_draw` dengan isolasi ketat `lib/src/core/`:**
   - `lib/src/core/` hanya memakai Dart standar (tanpa `package:flutter` atau `dart:ui`), diverifikasi otomatis di CI (`T0.04`).
   - Generator geometri di `core/` menghasilkan `OpSet` (`move`, `lineTo`, `bcurveTo`) dan titik poligon murni; `lib/src/render/` mengonversinya menjadi `ui.Path` dan `Canvas`.
3. **Self-port `roughjs@4.6.4` dan `perfect-freehand@1.2.0` ke `lib/src/core/`** (berlisensi MIT dengan atribusi di `NOTICE` dan `THIRD_PARTY_LICENSES`), **bukan** memakai package `pub.dev` pihak ketiga.
4. **PRNG berseed deterministik (`RoughRandom`):** Hitung `(48271 * seed).toSigned(32)` dan `(seed & 0x7fffffff) / 2147483648.0` agar semantik overflow 32-bit bertanda identik di Dart VM, `dart2js` (dalam batas presisi 53-bit IEEE-754: `48271 * 2^31 ≈ 1.04e14 < 2^53`), dan `dart2wasm`. Jika `seed == 0` muncul di JSON buatan tangan, tangani secara deterministik.

## Alasan

- Package `pub.dev` `rough_flutter` (`0.1.2`) dan `perfect_freehand` (`^2.5.2+1`) langsung meng-import `package:flutter` / `dart:ui`, sehingga melanggar aturan isolasi `core/`.
- Excalidraw `v0.18.1` bergantung pada detail spesifik `roughjs@4.6.4` (`preserveVertices`, `disableMultiStroke`, `fillShapeRoughnessGain`, `RoughGenerator.path()` untuk bentuk membulat dan elbow arrow) serta urutan konsumsi RNG dan `Math.round(-0.5)` (`(x + 0.5).floorToDouble()` di Dart).
- Uji spike menunjukkan self-port mencapai `maxDiff = 0.0` (PRNG & line/curve), `<= 2.84e-14` (fill & shape dasar), dan `<= 2.84e-14` (freedraw outline).

## Konsekuensi

- Kode port `roughjs@4.6.4` dan `perfect-freehand@1.2.0` dirawat langsung di dalam repositori ini beserta tes regresi golden terhadap oracle `v0.18.1`.
- Semua file atribusi (`NOTICE`, `THIRD_PARTY_LICENSES`) wajib mencantumkan lisensi MIT untuk Excalidraw, `roughjs`, `perfect-freehand`, dan dependensi algoritma lain yang diport (`T0.05`).
- `RoughRandom` dan modul `core/` dilarang mengandalkan `identical(int, double)` yang berbeda antara `dart2js` dan `dart2wasm` (`S0.15`).
