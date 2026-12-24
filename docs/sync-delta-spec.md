# Spesifikasi Format Delta Sinkronisasi (`mi_draw` v0.4)

- **Status:** Accepted (T4.01)
- **Tanggal:** 24 Desember 2026
- **Versi Acuan Excalidraw:** `@excalidraw/excalidraw@0.18.1` (skema dokumen `v2`)
- **Dokumen Terkait:**
  - [PRD.md](../PRD.md) (`FR-10`, `FR-11`, `NFR-03`)
  - [TASKS.md](../TASKS.md) (`T4.01`–`T4.07`)
  - [ADR-0006](./adr/0006-sync-compatible-delta-history-and-schema-migration.md)
  - [Spike S0.14: History & Delta](./spikes/history-delta.md)

---

## 1. Tujuan & Ruang Lingkup

Dokumen ini menetapkan spesifikasi format **delta sinkronisasi** (`MiDrawChange` dan `MiDrawElementDelta`) yang dipancarkan oleh `MiDrawController.onChange` (`T4.02`) dan dikonsumsi oleh `reconcileElements` (`T4.03`–`T4.04`) serta `applyRemoteChanges` (`T4.05`).

### Dalam cakupan
- Kontrak metadata wajib per elemen: `id`, `version`, `versionNonce`, `isDeleted`, `index`, dan `updated`.
- Struktur envelope JSON & Dart murni (`lib/src/core/sync/`, bebas Flutter/`dart:ui`).
- Pemisahan tegas antara **sync delta** (berversi, untuk jaringan/klien lain) dan **history delta** (`ElementsChange`, tanpa versi, untuk undo/redo lokal).
- Aturan rekonsiliasi, coalescing/throttle, pencegahan echo loop, dan penanganan edge case.

### Di luar cakupan
- Protokol transport (WebSocket, WebRTC, HTTP, Firestore, dsb.).
- Server kolaborasi, autentikasi, atau penyimpanan persisten.
- Penggabungan CRDT internal (Yjs/Automerge) — sumber kebenaran tetap model `version` + `versionNonce` Excalidraw (`PRD.md` Non-Goals & Prinsip 1).

---

## 2. Pemisahan `Sync Delta` vs `History Delta`

Sesuai [ADR-0006](./adr/0006-sync-compatible-delta-history-and-schema-migration.md), keduanya berbagi pipeline deteksi perubahan `Store` (`versionNonce` diffing $O(N)$), tetapi memiliki representasi berbeda:

| Aspek | History Delta (`ElementsChange`) | Sync Delta (`MiDrawChange`) |
|---|---|---|
| Lokasi | `lib/src/core/history/` | `lib/src/core/sync/` (target `T4.02`–`T4.05`) |
| Tujuan | Stack undo/redo lokal (`History`) | Event `onChange` & rekonsiliasi antar klien |
| Granularitas | Properti (`PropDelta`: `deleted`/`inserted`) | Snapshot elemen pasca-mutasi (`ExcalidrawElement`) |
| `id`, `version`, `versionNonce`, `updated`, `seed` | **Dibuang** (`ElementsChange.strippedProps`) | **Wajib dipertahankan** utuh |
| Mutasi saat undo/redo | Membuat `version`, `versionNonce`, `updated` baru via `bumpElementVersion` | Dipancarkan ulang sebagai perubahan baru sehingga peer menerimanya |
| Pengaruh perubahan remote | `CaptureUpdateAction.never` (tidak masuk `undoStack`) | Tidak di-echo kembali ke `onChange` outbound |

> **Alasan memilih snapshot elemen pasca-mutasi untuk wire delta:** `reconcileElements` di Excalidraw `v0.18.1` beroperasi per-elemen (membandingkan `version` dan `versionNonce` dari elemen lengkap). Mengirim snapshot elemen penuh menghilangkan risiko *partial state* ketika paket datang di luar urutan atau peer belum memiliki elemen tersebut, serta menjamin kompatibilitas round-trip dengan tipe elemen opak (`embeddable`, `iframe`, `magicframe`, atau tipe masa depan).

---

## 3. Metadata Wajib Per Elemen

Setiap elemen di dalam delta sinkronisasi wajib membawa field berikut (mengikuti `ExcalidrawElement` di `lib/src/core/model/excalidraw_element.dart`):

| Field | Tipe | Invarian | Sumber di `mi_draw` |
|---|---|---|---|
| `id` | `String` | Non-empty, unik per elemen dalam satu scene. Tidak pernah berubah sepanjang hidup elemen. | `ExcalidrawElement.id` |
| `version` | `int` | Monotonik naik (`>= 1`). Setiap mutasi lokal (termasuk soft-delete, undo, redo) menaikkan `version` minimal `+1`. | `bumpElementVersion` / `mutateElement` |
| `versionNonce` | `int` | Integer non-negatif 31-bit (`0 <= n < 0x7fffffff`), kompatibel dengan `randomInteger()` Excalidraw. **Harus berbeda** dari nilai sebelumnya saat `version` dinaikkan. | `generateVersionNonce(exclude: prev)` |
| `isDeleted` | `bool` | Tombstone soft-delete. Elemen yang dihapus **tidak dibuang** dari delta maupun `Store.snapshot`, melainkan dikirim dengan `isDeleted: true`. | `softDeleteElement` |
| `index` | `String?` | Kunci urutan z-order fractional index base-62 (`'0'..'9','A'..'Z','a'..'z'`), valid menurut `fractional_index.dart`. | `lib/src/core/z_order/` |
| `updated` | `int` | Timestamp epoch milliseconds saat mutasi terjadi. **Hanya informasional**; tidak pernah dipakai untuk resolusi konflik. | `DateTime.now().millisecondsSinceEpoch` |

---

## 4. Struktur Data & Skema JSON

### 4.1 Klasifikasi Operasi Elemen (`MiDrawElementDeltaKind`)

```text
added    : elemen belum ada di snapshot sebelumnya (atau berubah dari isDeleted: true -> false)
updated  : elemen sudah ada dan tetap isDeleted: false, tetapi versionNonce/properti berubah
removed  : elemen berubah dari isDeleted: false -> true (soft-delete tombstone)
```

### 4.2 Asal Perubahan (`MiDrawChangeSource`)

```text
local    : mutasi langsung oleh pengguna di instance ini (gambar, drag, properti, hapus, paste, dsb.)
history  : mutasi hasil undo() atau redo() lokal (tetap menaikkan version & dipancarkan ke peer)
remote   : mutasi hasil applyRemoteChanges() (secara default TIDAK memicu echo outbound)
```

### 4.3 Envelope `MiDrawChange`

Satu event `onChange` membawa envelope `MiDrawChange`:

| Field | Tipe | Wajib | Keterangan |
|---|---|---|---|
| `type` | `String` | Ya | Konstanta `"mi_draw/delta"`. |
| `schemaVersion` | `int` | Ya | Versi format delta saat ini: `1`. |
| `source` | `String` | Ya | `"local"`, `"history"`, atau `"remote"`. |
| `timestamp` | `int` | Ya | Epoch ms saat batch delta dibuat (informasional). |
| `isCommitted` | `bool` | Ya | `true` untuk commit final (`CaptureUpdateAction.immediately`); `false` untuk frame interaktif (`CaptureUpdateAction.eventually`). |
| `deltas` | `List<MiDrawElementDelta>` | Ya | Daftar delta elemen pasca-mutasi (unik per `id` setelah coalescing). |
| `elements` | `List<Map<String, Object?>>?` | Tidak | Opsional snapshot scene penuh (diisi saat listener meminta snapshot bersama delta, `T4.02`). |
| `files` | `Map<String, BinaryFileData>?` | Tidak | Opsional penambahan/pembaruan `BinaryFiles` yang direferensikan elemen `image` baru. |

### 4.4 Item `MiDrawElementDelta`

| Field | Tipe | Wajib | Keterangan |
|---|---|---|---|
| `op` | `String` | Ya | `"added"`, `"updated"`, atau `"removed"`. |
| `id` | `String` | Ya | Harus sama dengan `element.id`. |
| `version` | `int` | Ya | Harus sama dengan `element.version`. |
| `versionNonce` | `int` | Ya | Harus sama dengan `element.versionNonce`. |
| `isDeleted` | `bool` | Ya | Harus sama dengan `element.isDeleted`. |
| `index` | `String?` | Tidak | Harus sama dengan `element.index` (bila ada). |
| `element` | `Map<String, Object?>` | Ya | Representasi JSON lengkap hasil `ExcalidrawElement.toJson()` (termasuk properti tak dikenal). |

> **Redundansi terkendali:** `id`, `version`, `versionNonce`, `isDeleted`, dan `index` tersedia di level atas `MiDrawElementDelta` agar router/transport/server dapat menginspeksi, menyaring, atau mendeduplikasi delta **tanpa** mem-parse seluruh payload `element`.

### 4.5 Contoh Payload JSON

```json
{
  "type": "mi_draw/delta",
  "schemaVersion": 1,
  "source": "local",
  "timestamp": 1766549000000,
  "isCommitted": true,
  "deltas": [
    {
      "op": "added",
      "id": "el-rect-1",
      "version": 1,
      "versionNonce": 1048576,
      "isDeleted": false,
      "index": "a0",
      "element": {
        "id": "el-rect-1",
        "type": "rectangle",
        "x": 100,
        "y": 120,
        "width": 200,
        "height": 100,
        "angle": 0,
        "strokeColor": "#1e1e1e",
        "backgroundColor": "transparent",
        "fillStyle": "solid",
        "strokeWidth": 2,
        "strokeStyle": "solid",
        "roughness": 1,
        "opacity": 100,
        "seed": 42,
        "version": 1,
        "versionNonce": 1048576,
        "index": "a0",
        "isDeleted": false,
        "groupIds": [],
        "frameId": null,
        "roundness": { "type": 3 },
        "boundElements": null,
        "updated": 1766549000000,
        "link": null,
        "locked": false
      }
    },
    {
      "op": "updated",
      "id": "el-rect-2",
      "version": 4,
      "versionNonce": 883219,
      "isDeleted": false,
      "index": "a1",
      "element": {
        "id": "el-rect-2",
        "type": "rectangle",
        "x": 360,
        "y": 120,
        "width": 160,
        "height": 90,
        "version": 4,
        "versionNonce": 883219,
        "index": "a1",
        "isDeleted": false,
        "updated": 1766549000000
      }
    },
    {
      "op": "removed",
      "id": "el-note-old",
      "version": 7,
      "versionNonce": 512093,
      "isDeleted": true,
      "index": "a2",
      "element": {
        "id": "el-note-old",
        "type": "text",
        "version": 7,
        "versionNonce": 512093,
        "index": "a2",
        "isDeleted": true,
        "updated": 1766549000000
      }
    }
  ]
}
```

*(Field standar pada `el-rect-2` dan `el-note-old` diringkas pada contoh di atas; implementasi aktual selalu mengirim hasil lengkap `toJson()`.)*

---

## 5. Kontrak Rekonsiliasi (`T4.03`–`T4.05`)

Aturan resolusi konflik mengikuti `reconcileElements` di Excalidraw `v0.18.1`:

1. **Perlindungan edit lokal yang sedang berlangsung (`T4.05`):**
   Elemen remote **ditolak sementara** bila `id`-nya sedang aktif diedit secara lokal (misalnya `editingTextElement`, target resize/rotate/move/freedraw aktif, atau `newElement`).
2. **Perbandingan `version`:**
   - `local.version > remote.version` → pertahankan `local`.
   - `remote.version > local.version` → terima `remote`.
3. **Tie-break `versionNonce` (saat `local.version == remote.version`):**
   - `local.versionNonce < remote.versionNonce` → pertahankan `local` (nilai `versionNonce` **lebih kecil menang**, sesuai Excalidraw `v0.18.1`).
   - `remote.versionNonce < local.versionNonce` → terima `remote`.
   - `local.versionNonce == remote.versionNonce` → identik (no-op idempoten).
4. **Elemen remote baru:**
   Bila `id` belum ada di lokal, terima elemen remote (termasuk bila `isDeleted: true`, agar tombstone tidak hilang dan mencegah elemen hidup kembali pada rekonsiliasi berikutnya).
5. **Urutan z-order / `index` (`T4.04`):**
   - Hasil rekonsiliasi diurutkan dengan `orderByFractionalIndex`.
   - Bila dua elemen memiliki `index` bentrok atau tidak valid, jalankan `syncInvalidIndices` secara deterministik (tie-break konsisten di semua klien).

---

## 6. Aturan Coalescing, Throttle, & Pencegahan Loop (`T4.02`)

1. **Coalescing per `id`:**
   Jika elemen yang sama bermutasi beberapa kali dalam satu jendela throttle (misalnya 60 Hz drag ticks), hanya delta **terbaru** (dengan `version` tertinggi / `versionNonce` terbaru) yang dikirim.
2. **Transisi operasi saat coalescing:**
   - `added` + `updated` → tetap `added` (dengan elemen terbaru).
   - `added` + `removed` → tetap dikirim sebagai `removed` jika `added` sebelumnya sudah sempat terkirim, atau **dibatalkan** bila keduanya terjadi dalam jendela buffer yang sama sebelum flush pertama.
   - `updated` + `removed` → menjadi `removed` (dengan elemen terbaru).
   - `removed` + `added` (misalnya undo hapus dalam satu batch) → menjadi `updated` atau `added` dengan `version` terbaru.
3. **Commit flush:**
   Event `CaptureUpdateAction.immediately` (misalnya pointer-up) harus mengizinkan flush segera agar peer menerima state akhir tanpa tertahan throttle.
4. **Pencegahan echo loop:**
   Mutasi dari `applyRemoteChanges` menggunakan `CaptureUpdateAction.never` dan `source: remote`, sehingga **tidak boleh** dipancarkan ulang sebagai delta outbound lokal.

---

## 7. Penanganan Kasus Tepi & Validasi

| Kasus | Perilaku Wajib |
|---|---|
| `version` negatif atau hilang di payload masuk | Normalisasi ke minimal `1` (atau tolak item bila payload JSON korup). |
| `versionNonce` di luar rentang atau hilang | Diperlakukan sebagai `0` untuk perbandingan hanya bila parser toleran diaktifkan; mutasi lokal baru wajib menghasilkan nilai `0 <= n < 0x7fffffff`. |
| Elemen `embeddable`, `iframe`, `magicframe`, atau `type` masa depan | Disimpan sebagai `OpaqueElement` dan diteruskan utuh beserta seluruh properti tak dikenalnya (`T1.05`). |
| Metadata header (`id`/`version`/`versionNonce`/`isDeleted`) tidak cocok dengan field di dalam `element` | **Tolak** item delta tersebut (validation error) atau laporkan diagnostik; jangan diam-diam mencampur metadata yang bertentangan. |
| Clock skew (`updated` berbeda antar perangkat) | Diabaikan oleh logika rekonsiliasi; konflik hanya ditentukan oleh `version` dan `versionNonce`. |
| Elemen `isDeleted: true` datang untuk `id` yang tidak dikenal lokal | Tetap diterima sebagai tombstone (tidak dirender) agar konsisten dengan state global. |
| Urutan kedatangan paket tidak berurutan / duplikat | Bersifat **idempoten** karena perbandingan `version` + `versionNonce` bersifat deterministik dan komutatif. |

---

## 8. Rancangan Tipe Dart Murni (`lib/src/core/sync/`, target `T4.02`–`T4.05`)

Seluruh tipe berada di `lib/src/core/sync/` tanpa import `package:flutter` atau `dart:ui`:

- `enum MiDrawElementDeltaOp { added, updated, removed }`
- `enum MiDrawChangeSource { local, history, remote }`
- `class MiDrawElementDelta` — `op`, `id`, `version`, `versionNonce`, `isDeleted`, `index`, `element` (`ExcalidrawElement`), `toJson()`, `fromJson()`
- `class MiDrawChange` — `type` (`'mi_draw/delta'`), `schemaVersion` (`1`), `source`, `timestamp`, `isCommitted`, `deltas`, `files`, `snapshotElements` (opsional), `toJson()`, `fromJson()`
- `reconcileElements(...)` — pure function di `lib/src/core/sync/reconcile.dart` (`T4.03`–`T4.04`).

---

## 9. Ringkasan Kriteria Selesai (`T4.01`)

- [x] Spesifikasi metadata wajib (`id`, `version`, `versionNonce`, `isDeleted`, `index`, `updated`) terdokumentasi.
- [x] Format envelope JSON & Dart murni terdokumentasi lengkap dengan contoh.
- [x] Pemisahan terhadap `ElementsChange` (history) ditegaskan sesuai ADR-0006.
- [x] Kontrak rekonsiliasi, coalescing/throttle, pencegahan loop, dan kasus tepi ditetapkan sebagai dasar `T4.02`–`T4.07`.
