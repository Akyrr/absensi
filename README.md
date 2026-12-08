# E-Absensi — Database

Dokumen operasional: cara menjalankan skema, konvensi migrasi, dan backup/restore. Pembahasan desain (ERD, ringkasan tabel, deviasi PRD, keputusan teknis, peta arsitektur) ada di [DESAIN.md](./DESAIN.md).

| Item | Nilai |
|---|---|
| DBMS | PostgreSQL (diuji pada PostgreSQL 18.6 / Windows) |
| Folder DDL | [`sql/`](./sql) — migrasi `NNN_keterangan.sql`, dijalankan berurutan dari `001` |
| Backup | [`absensi.dump`](./dump/absensi.dump) (snapshot skema + seed) |
| Info/Desain | [DESAIN.md](./DESAIN.md) (baseline Epic 1-10) · [DESAIN_REVISI6.md](./DESAIN_REVISI6.md) (kondisi berlaku: Epic 4/11/12/13 + perubahan Revisi 6) |

## Cara menjalankan

### DB baru (setup dari nol)

Buat database dengan encoding UTF8, lalu jalankan **seluruh** migrasi di `database\sql\` — urutannya dijamin nama file `NNN_...` (zero-padded), jadi perintah tidak perlu diubah saat ada file baru:

```powershell
createdb -U user lu -E UTF8 absensi

Get-ChildItem database\sql\*.sql | Sort-Object Name | ForEach-Object {
    Write-Host "==> $($_.Name)"
    psql -U user lu -d absensi -v ON_ERROR_STOP=1 -f $_.FullName
    if ($LASTEXITCODE -ne 0) { throw "Gagal di $($_.Name)" }
}
```

Cek hasilnya:

```sql
SELECT count(*) FROM roles;                          -- 7 (seed tetap)
SELECT code, module FROM permissions ORDER BY code;  -- daftar izin yang aktif
```

### DB yang sudah berjalan

Jalankan **hanya file migrasi terbaru** yang belum pernah dijalankan pada DB tersebut — file lama tidak perlu diulang karena sudah terpasang:

```powershell
# ganti NNN_keterangan.sql dengan nama file migrasi terbaru
psql -U user lu -d absensi -v ON_ERROR_STOP=1 -f database\sql\NNN_keterangan.sql
```

**Idempotensi:** file migrasi **Revisi 6 (`036`-`049`)** aman dijalankan berulang (`CREATE ... IF NOT EXISTS`, `ON CONFLICT`, `DROP ... IF EXISTS`, guard `DO $$`). Rantai penuh `001`-`049` **tidak** dirancang untuk diulang dari awal pada DB yang sudah termigrasi, karena migrasi lama bersifat final dan sebagian kolomnya sudah dihapus (contoh: `001` masih menyebut `users.nisn` yang dihapus `036`). Untuk menguji rantai penuh, buat database baru lalu jalankan `001`-`049` berurutan.

## Konvensi file migrasi

| Aturan | Rincian |
|---|---|
| Penamaan | `NNN_keterangan.sql` berurutan — `003_...`, `004_...`, dst. Nama mencerminkan perubahan |
| Source of truth | **File SQL** — setiap perubahan skema = **file baru**. File yang sudah pernah dijalankan bersifat **final**: tidak diedit lagi, perbaikan apa pun = file migrasi berikutnya |
| Urutan | File dijalankan menaik (`001` → `002` → `003` → ...). Jangan pernah menyisipkan nomor di tengah |
| Isi file | Keterangan perubahan (komentar) → DDL → `COMMENT ON ...` sinkron ke DB |
| Transaksi | Dibungkus `BEGIN;` ... `COMMIT;` |
| Idempotent | Aman dijalankan berulang pada DB dengan status apa pun |
| Encoding | **Murni ASCII** — tidak boleh memuat `→`, `—`, atau emoji agar aman di koneksi encoding apa pun |

### Proses penambahan permission (Epic 3+)

Setiap epic baru **wajib menambahkan permission modulnya** ke tabel `permissions` + pemberiannya ke `role_permissions` lewat file migrasi masing-masing (contoh: `004` menambahkan 7 permission Epic 2; `017` menambahkan 23 permission Epic 3/4; `024` menambahkan 13 permission Epic 5/6; `029` menambahkan 8 permission Epic 7/8; `032` menambahkan 5 permission Epic 9; `035` menambahkan 1 permission Epic 10). Sejak Revisi 6, `045` menetapkan ulang seluruh RBAC kanonik. Total pada DB bersih: **76 permission dan 184 `role_permissions`**. FK ke `users.id` pada tabel epic berikutnya juga wajib `ON DELETE RESTRICT` (dibutuhkan F2.6 - akun hanya boleh dihapus tanpa riwayat).

### Migrasi Revisi 6 (036-049)

| File | Isi |
|---|---|
| `036_epic1_epic2_account_revision6.sql` | Hapus `users.nisn`, `deactivation_reason`, `archived`, CHECK status |
| `037_epic3_master_data_revision6.sql` | `class_unassigned_at`, NIP unik, partial unique wali kelas, `semester` |
| `038_epic4_schedule_calendar.sql` | `schedule_templates`, `school_holidays`, `school_activities`, reshape `schedules` |
| `039_epic5_6_7_operational.sql` | Absensi siswa/guru/jurnal, izin, surat, alpha |
| `040_epic8_activity_attendance.sql` | `activity_attendances` berbasis kegiatan terpusat |
| `041_epic10_migration_history.sql` | Riwayat migrasi tahun ajaran kanonik |
| `042_epic11_export_jobs.sql` | Tabel utilitas `export_jobs` |
| `043_epic12_notifications.sql` | Tabel `notifications` |
| `044_epic13_activity_logs.sql` | `activity_logs` kanonik + idempotency |
| `045_permissions_revision6.sql` | 76 permission + 184 grant kanonik |
| `046_cleanup_revision6_functions.sql` | Pembersihan fungsi pasca rename/hapus kolom |
| `047_students_class_unassigned_insert.sql` | `class_unassigned_at` terisi saat INSERT siswa tanpa kelas |
| `048_dummy_accounts.sql` | 7 akun dummy (satu per role) + kelas/mapel demo untuk API testing |
| `049_dummy_accounts_contact_update.sql` | Kompatibilitas kontak akun dummy untuk DB yang sempat memakai `@demo.local` |

### Akun dummy (API testing)

Migrasi `048` menanam akun demo dengan password sama: **`12345`**. Domain `@example.com` dipakai karena reserved (OTP tidak masuk inbox nyata).

| Email | Username | Role | Profil |
|---|---|---|---|
| `admin@example.com` | `admin` | `admin` | - |
| `waka.kurikulum@example.com` | `wakakur` | `waka_kurikulum` | - |
| `waka.kesiswaan@example.com` | `wakasis` | `waka_kesiswaan` | - |
| `guru@example.com` | `guru` | `guru_mapel` | teacher `DEMO-NIP-001` |
| `wali@example.com` | `wali` | `wali_kelas` | teacher `DEMO-NIP-002`, wali kelas `X Demo` |
| `siswa.inti@example.com` | `siswainti` | `siswa_inti` | NISN `0000000001`, kelas `X Demo`, Ketua Kelas |
| `siswa@example.com` | `siswa` | `siswa` | NISN `0000000002`, kelas `X Demo` |

Tahun ajaran demo `2026/2027` hanya diaktifkan bila belum ada tahun ajaran aktif. Data ini untuk pengujian, jangan dijalankan di DB produksi.

Migrasi `049` hanya untuk DB yang sempat menjalankan draft awal `048` (`@demo.local`); pada instalasi baru file ini no-op.

## Berbagi database (dump & restore)

Menyalin database **beserta isinya** ke mesin lain memakai `pg_dump` format custom. Untuk setup dari nol (skema + seed saja), kirim **seluruh file `.sql` di folder [`sql/`](./sql/)** — penerimanya cukup ikut bagian *Cara menjalankan*.

### Membuat dump

```powershell
pg_dump -U user lu -Fc --no-owner -f database\dump\absensi.dump absensi
```

| Opsi | Fungsi |
|---|---|
| `-Fc` | format custom terkompresi; direstore dengan `pg_restore` |
| `--no-owner` | objek dimiliki oleh role yang me-restore — tidak bergantung pada role pembuat |
| tanpa `--no-privileges` | grant `PUBLIC` ikut terbawa (lihat [DESAIN.md](./DESAIN.md) bagian 6.2) |

Dump dibuat tanpa referensi role tertentu, sehingga aman direstore di cluster mana pun. `pg_dumpall --globals-only` **tidak** dipakai untuk dibagikan karena file tersebut memuat hash password seluruh role cluster.

### Restore dump (bila menerima `absensi.dump`)

Dipakai bila kamu menerima file `absensi.dump` dari tim/QA (snapshot skema + data). Untuk DB kosong yang dibangun dari file SQL, lewati bagian ini.

Prasyarat: PostgreSQL terpasang, versi `pg_dump`/`pg_restore` di mesin penerima sama atau lebih baru.

```powershell
# 1. Buat database dengan encoding UTF8
createdb -U <user> -E UTF8 absensi

# 2. Restore dump
pg_restore -U <user> --no-owner -d absensi absensi.dump

# 3. Terapkan akses & encoding (002 idempotent, aman dijalankan berulang)
psql -U <user> -d absensi -v ON_ERROR_STOP=1 -f database\sql\002_access_and_encoding.sql
```

Dua catatan operasional:

- **`-U <user>` wajib diisi.** Tanpa itu utilitas PostgreSQL memakai nama user sistem operasi; bila tidak cocok dengan role di server, muncul `password authentication failed for user "..."`.
- **Langkah 3 wajib** karena dua hal tidak ikut terdump: setting level database (`client_encoding`) dibentuk ulang oleh `002`, dan `ALTER DEFAULT PRIVILEGES` dibuat untuk role penerima sehingga objek yang dibuat berikutnya otomatis punya hak baca-tulis.

### Verifikasi setelah restore

```sql
SHOW client_encoding;                 -- UTF8
SELECT count(*) FROM roles;           -- 7 (seed tetap)
SELECT code, module FROM permissions ORDER BY code;  -- izin yang ikut dump
SELECT count(*) FROM users;           -- sesuai isi saat dump dibuat
SELECT count(*) FROM pg_default_acl;  -- 2 baris, milik role penerima
SELECT current_user;                  -- role yang me-restore
```
