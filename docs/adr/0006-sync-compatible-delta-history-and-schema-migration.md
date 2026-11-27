# ADR-0006: Property-Level Delta History Kompatibel Sinkronisasi & Kebijakan Migrasi `restore`

- **Status:** Accepted
- **Tanggal:** 2026-11-27
- **Spike Terkait:** [restore-migration.md](../spikes/restore-migration.md), [history-delta.md](../spikes/history-delta.md)

## Konteks

`mi_draw` harus mendukung undo/redo yang akurat sekaligus siap untuk sinkronisasi multiplayer melalui `onChange` delta dan `applyRemoteChanges` berbasis `version`/`versionNonce` (`FR-08`, `FR-10`, `FR-11`), tanpa mengorbankan memori atau merusak edit lokal/remote yang berjalan bersamaan. Selain itu, loader file `.excalidraw` harus menormalisasi file versi lama sambil mempertahankan field dan tipe elemen yang tidak dikenal (`PRD.md` Prinsip 2).

## Keputusan

### A. Arsitektur History & Sync (`lib/src/core/history/` & `lib/src/core/sync/`, `T2.26`, `T4.01`–`T4.06`)
1. **Adopsi Model Property-Level Delta History + Structural Snapshot Store dari Excalidraw `v0.18.1`:**
   - Implementasikan `Store`, `Snapshot`, `Delta<T>`, `ElementsChange` (`added`, `removed`, `updated`), `AppStateChange`, dan `History` (`undoStack`, `redoStack`).
   - Kelompokkan tick pointer/gesture menjadi 1 langkah undo melalui `CaptureUpdateAction` (`eventually` selama drag/draw, `immediately` saat commit/pointer-up, `never` untuk perubahan remote).
2. **Resolusi Konflik Undo Multiplayer (`applyLatestChanges`):**
   - Pada setiap `History.push` / `undo` / `redo`, jalankan `entry.inverse().applyLatestChanges(prevElements)` sehingga undo hanya membalikkan properti milik pengguna lokal tanpa menimpa properti lain maupun elemen baru dari peer remote, dan tidak kembali ke nilai pre-remote yang sudah basi.
3. **Proteksi Edit Berlangsung (`filterUncomittedElements` & `reconcile`):**
   - `applyRemoteChanges` memakai `CaptureUpdateAction.never` + `Store.filterUncomittedElements` dan `reconcileElements` (aturan `version` lebih tinggi menang, tie-break `versionNonce` lebih kecil, serta menunda timpaan pada elemen yang sedang diedit aktif secara lokal).
4. **Pemisahan `ElementsChange` (History) vs `onChange` Delta (Sync):**
   - `ElementsChange` di stack undo/redo mengabaikan `version`, `versionNonce`, `updated`, dan `seed` agar perbandingan perubahan properti tetap akurat dan menaikkan `version`/`versionNonce` baru saat undo/redo dijalankan.
   - Stream `onChange` publik untuk sinkronisasi (`T4.01`–`T4.02`) **wajib menyertakan snapshot/delta pasca-mutasi beserta `id`, `version`, `versionNonce`, `isDeleted`, dan `index`** agar peer dapat melakukan rekonsiliasi secara valid.

### B. Kebijakan Normalisasi File Lama (`lib/src/core/serialization/restore`, `T1.08`)
1. Terapkan seluruh daftar aturan normalisasi v1→v2 dari `S0.13` (`selection` filter, dimensi negatif, `strokeSharpness` → `roundness`, `boundElementIds` → `boundElements`, `"draw"` → `"line"`, normalisasi `points[0]` linear non-nol, perbaikan `frameId`/`containerId`/binding menggantung, migrasi `zoom`/`gridSize`/`openSidebar`, dan `.excalidrawlib` v1→v2).
2. **Perbedaan disengaja dari Excalidraw `v0.18.1`:**
   - **Tipe elemen tak dikenal (`T1.05`):** Berbeda dengan upstream yang membuangnya (`return null`), `mi_draw` **wajib mempertahankan tipe elemen tak dikenal secara opak** beserta seluruh field-nya agar round-trip tetap lossless.
   - **Perbaikan 3 bug upstream `v0.18.1`:** tangani `points` yang `undefined`/non-list pada linear element tanpa crash; teruskan `fontSize` hasil parsing dari string `"font"` ke `detectLineHeight` agar `lineHeight` tidak menjadi `NaN`/`null`; jalankan migrasi `isSidebarDocked` setelah pengisian nilai default `appState` agar nilai `true` tidak tertimpa balik ke `false`.

## Alasan

- Snapshot full-scene gagal pada `T4.06` (menimpa edit remote saat undo) dan boros memori untuk scene 2.000 elemen, sementara CRDT internal (Yjs/Automerge) bertentangan dengan Non-Tujuan PRD dan model `version`/`versionNonce` Excalidraw.
- Kedua prototipe murni Dart telah terverifikasi langsung terhadap modul Excalidraw `v0.18.1` (`3,072/3,072` check pada `restore` dan `100/100` check pada `history`).

## Konsekuensi

- Diperlukan dua representasi delta yang terpisah namun berbagi pipeline deteksi perubahan berbasis `Store`: `HistoryEntry` (property delta bebas version untuk undo/redo) dan payload `MiDrawChange` (elemen pasca-mutasi ber-versi untuk `onChange` sinkronisasi).
- Fitur `resolveConflicts` yang mengikat container/panah terikat pada undo/redo diaktifkan bertahap setelah `T3.01`–`T3.06` selesai.
