# ADR-0007: Constraint Minimum Flutter/Dart SDK & Dukungan Renderer Web/Platform

- **Status:** Accepted
- **Tanggal:** 2026-11-27
- **Spike Terkait:** [sdk-and-web-renderer.md](../spikes/sdk-and-web-renderer.md)

## Konteks

`pubspec.yaml` awal hasil template membawa `sdk: ^3.14.0` bersama placeholder `flutter: ">=1.17.0"`, sedangkan renderer Web di Flutter telah berevolusi menuju CanvasKit dan SkWasm. Tugas `T0.02` membutuhkan penetapan constraint SDK resmi serta kejelasan matriks dukungan platform & renderer.

## Keputusan

1. **Constraint SDK Paket `mi_draw` (`pubspec.yaml`, diterapkan di `T0.02`):**
   - Gunakan baseline teruji sebagai default:
     ```yaml
     environment:
       sdk: ^3.14.0
       flutter: ">=3.50.0"
     ```
   - `example/pubspec.yaml` mengikuti minimum yang diminta `material_ui: 1.11.1` (`sdk: ^3.13.0`, `flutter: ">=3.47.0"`) atau menyelaraskan ke `^3.14.0` / `">=3.50.0"`.
   - *(Catatan evolusi opsional:* floor teoretis minimum untuk library inti tanpa `material_ui` dan tanpa sintaks Dart `>=3.10` adalah `sdk: ^3.8.0` / `flutter: ">=3.32.0"` karena `flutter_lints: ^6.0.0` dan `--wasm` stabil tersedia di sana; penurunan floor hanya boleh dilakukan jika kelak tersedia CI matrix untuk versi tersebut.)
2. **Dukungan Renderer Web (`Flutter 3.50.0`):**
   - **Didukung resmi:** **CanvasKit (`dart2js`, default)** dan **SkWasm (`dart2wasm`, `--wasm`)** beserta fallback otomatis ke CanvasKit pada browser tanpa WasmGC.
   - **Tidak didukung:** HTML renderer (sudah dihapus dari `flutter build web` pada Flutter `3.50.0` dan tidak kompatibel dengan paritas `Path`/`ImageFilter`/`toImage`).
   - **Independensi `COOP`/`COEP`:** `mi_draw` wajib berjalan penuh di CanvasKit dan SkWasm single-threaded tanpa mengharuskan host app menyetel header `Cross-Origin-Opener-Policy` / `Cross-Origin-Embedder-Policy`; header tersebut bersifat opsional bagi host app bila menginginkan akselerasi multi-thread (terukur menurunkan export PNG dari `107 ms`/`169 ms` menjadi `14 ms`).
3. **Matriks Platform Resmi:**
   - **Utama (Tier-1, diuji rutin tiap rilis):** **Android** (Impeller/Skia), **iOS** (Impeller Metal), dan **Web** (CanvasKit & SkWasm).
   - **Best-effort:** **Desktop** (`macOS`, `Windows`, `Linux`).

## Alasan

- `flutter: ">=1.17.0"` di template tidak valid berpasangan dengan `sdk: ^3.14.0` dan akan mengizinkan versi Flutter lama yang masih ber-HTML renderer secara teoretis.
- Pengujian `Chrome 158.0.8127.36` menunjukkan 0 error konsol/halaman, paritas PRNG `maxDiff: 0`, dan frame time `< 6.5 ms` (`2000_culled_1x`) baik pada CanvasKit maupun SkWasm.

## Konsekuensi

- Dokumentasi (`README.md`) perlu mencantumkan dukungan Flutter Web khusus CanvasKit / SkWasm dan mencatat perilaku opsional `COOP`/`COEP` untuk host app.
- Kode `core/` tetap harus kompatibel dengan dua model runtime Dart Web (`dart2js` dan `dart2wasm`).
