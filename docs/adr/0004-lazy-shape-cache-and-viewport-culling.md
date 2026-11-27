# ADR-0004: Lazy Per-Element `Path` Cache, Viewport Culling, & Pemisahan Layer Render

- **Status:** Accepted
- **Tanggal:** 2026-11-27
- **Spike Terkait:** [perf-cache.md](../spikes/perf-cache.md), [sdk-and-web-renderer.md](../spikes/sdk-and-web-renderer.md)

## Konteks

`PRD.md` (`NFR-01`, `NFR-04`) menargetkan **60 fps (`<= 16.67 ms`/frame)** pada scene 500 elemen, tetap layak pakai pada 2.000 elemen, dan waktu buka `< 300 ms`. Uji spike `S0.9` menunjukkan bahwa membangun 500 elemen sekaligus saat buka membutuhkan `418 ms` di Android entry-level (`SM A135F`), dan menggambar 2.000 elemen sekaligus (`197,548` path verbs) tanpa culling menembus `24.40–389.94 ms` di iOS dan Android.

## Keputusan

1. **Lazy `ShapeCache` per Elemen (`lib/src/render/`, `T1.30`):**
   - Cache objek fill & stroke `ui.Path` + world bounding box per elemen dengan kunci `(element.id, element.version, element.seed)`.
   - **Jangan membangun seluruh `ui.Path` secara eager saat `loadFromJson`:** generate hanya elemen yang masuk ke viewport saat `paint()`.
   - Terapkan batas kapasitas LRU (misalnya maks `2,000` entri atau anggaran op-count terukur) dan segera invalidasi saat `version`/`seed` berubah atau elemen dihapus.
2. **Viewport Culling Wajib (`T1.31`):**
   - Hitung `visibleWorldRect` ditambah padding stroke/roughness, dan lewati semua elemen yang bounding box-nya tidak beririsan.
   - Cache/reuse objek `ui.Paint` di luar loop elemen.
3. **Pemisahan Layer Statis & Interaktif:**
   - Pisahkan `StaticLayer` (elemen scene, dibungkus `RepaintBoundary` saat stabil) dari `InteractiveLayer` (seleksi, handle transform, pratinjau elemen baru, snap guide).
4. **Rencana Optimasi `M5` (`T5.02`):**
   - Tambahkan indeks spasial ringan (uniform grid / chunked bounds) untuk memangkas scan linear $O(N)$ culling yang masih memakan `~4–6 ms` pada CPU entry-level (`SM A135F`) untuk 2.000 elemen.

## Alasan

- Menyimpan 2.000 `ui.Path` ter-cache hanya menambah `~18.5 MB` RSS (`S0.9`), aman untuk mobile.
- Lazy generation menekan waktu buka awal jauh di bawah target `300 ms` (hanya elemen di viewport awal yang digenerate).
- Culling menurunkan `total p50` skenario `2000_culled_1x` menjadi `3.83 ms` (`iPhone`), `4.0–4.5 ms` (`Chrome`), dan `15.73 ms` (`SM A135F`).

## Konsekuensi

- Modul `ShapeCache` berada sepenuhnya di `lib/src/render/` (karena menyimpan `ui.Path`), sementara generator `OpSet` mentah tetap murni di `lib/src/core/` (ADR-0001).
- Scene 500/2.000 elemen yang di-zoom out ekstrem agar seluruh elemen terlihat sekaligus dapat mengalami penurunan fps di GPU mobile kelas bawah (hal yang diharapkan di Skia/Impeller ketika meraster ratusan ribu verb sekaligus) — dicatat sebagai karakteristik rendering wajar tanpa `saveLayer` berlebihan.
