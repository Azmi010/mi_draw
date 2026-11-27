# ADR-0003: Kebijakan Bundling Font Terverifikasi, Fallback, & Atribusi Lisensi

- **Status:** Accepted
- **Tanggal:** 2026-11-27
- **Spike Terkait:** [font-license-audit.md](../spikes/font-license-audit.md)

## Konteks

Excalidraw `v0.18.1` memakai beberapa keluarga font (`Excalifont`, `Virgil`, `Nunito`, `Lilita One`, `Comic Shanns`, `Xiaolai SC`, serta font lama `Helvetica`, `Cascadia`, `Liberation Sans`, dan fallback sistem `Segoe UI Emoji`). Kebijakan PRD melarang pengubahan/konversi file font berlisensi OFL dengan Reserved Font Name (RFN) serta mewajibkan verifikasi lisensi upstream sebelum bundling.

## Keputusan

1. **Bundel tepat 3 file font `.ttf` asli dari upstream (total `432,772` bytes / `~422.6 KB`):**
   - `Nunito[wght].ttf` (`v3.602`, **SIL OFL 1.1**, tanpa RFN eksplisit, `276,932` bytes) — dirender dengan `FontWeight.w500` (atau `FontVariation('wght', 500)`).
   - `LilitaOne-Regular.ttf` (`v1.002`, **SIL OFL 1.1**, RFN `Lilita` / `"Lilita One"`, `28,092` bytes) — dibundel tanpa modifikasi/renaming biner untuk menjaga status Original Version OFL.
   - `ComicShannsMono-Regular.ttf` (`v1.3.0`, **MIT**, `127,748` bytes).
2. **Jangan bundel font lainnya:**
   - **Excalifont (`5`) & Virgil (`1`):** Upstream hanya merilis `.woff2`. Uji perangkat (`S0.8`) membuktikan `.woff2` **gagal diam-diam di Android (`SM A135F`)** dan jatuh kembali ke Roboto, sementara konversi `.woff2` ke `.ttf` dilarang oleh kebijakan PRD (dan melanggar RFN `Virgil` jika memakai nama aslinya).
   - **Xiaolai SC (`100`):** Lisensi bersih SIL OFL 1.1 (`v3.126`), namun ukuran `Xiaolai-Regular.ttf` mencapai **`22.2 MB` (~21.2 MB)**; CJK diserahkan ke fallback sistem OS.
   - **Cascadia Code (`3`) & Liberation Sans (`9`):** Lisensi upstream masing-masing sudah terverifikasi sebagai SIL OFL 1.1 (menyelesaikan ambiguitas awal), tetapi tidak dibundel karena `Cascadia` berstatus deprecated dan `Liberation Sans` hanya `serverSide` di Excalidraw `v0.18.1`.
   - **Assistant (`4`), Helvetica (`2`), Segoe UI Emoji (`1000`):** Tidak dipakai / font sistem OS.
3. **Pelestarian `fontFamily` & Fallback:**
   - ID `fontFamily` asli pada JSON elemen teks **selalu dipertahankan** saat round-trip walaupun fontnya tidak dibundel.
   - Urutan fallback saat render: font kustom yang didaftarkan aplikasi host (opsional) → font terbundel yang sesuai kategori (`Nunito` untuk hand-drawn/sans fallback, `Comic Shanns Mono` untuk monospace fallback) → font sistem OS (CJK/Emoji).
4. **Kewajiban Atribusi (`T0.05`, `T1.26`, `T5.08`):**
   - Sertakan teks lengkap `SIL OFL 1.1` (termasuk baris `with Reserved Font Name Lilita`) dan lisensi `MIT` untuk ketiga font di `THIRD_PARTY_LICENSES`, `NOTICE`, serta bundel `OFL.txt` / `LICENSE.md` masing-masing di direktori aset font untuk memenuhi Kondisi 2 SIL OFL 1.1.

## Alasan

- Ketiga TTF terpilih sudah teruji identik (`<= 0.051 px` di Android `SM A135F`, iOS `27.0.1`, Chrome Web `158.0`, dan `flutter test` macOS), baik melalui `pubspec.yaml` maupun `FontLoader`.
- Tidak adanya `.woff2` decoding di Android Skia/Minikin menjadikan bundling `.woff2` tidak layak untuk platform utama Android.
- Menghindari `Xiaolai-Regular.ttf` menjaga footprint paket tetap di bawah `~450 KB` alih-alih membengkak >`21 MB`.

## Konsekuensi

- Teks `Excalifont` (default Excalidraw web) atau `Virgil` dari file web yang dibuka di `mi_draw` akan tampil menggunakan fallback (mis. `Nunito`) dengan dimensi `width`/`height` tersimpan tetap terjaga (per ADR-0002).
- Aplikasi host tetap dapat secara opsional mendaftarkan font TTF kustom melalui API konfigurasi/pemuat font (`T1.26`) tanpa mengubah paket inti `mi_draw`.
