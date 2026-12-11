# Desain Database Revisi 6 — E-Absensi

**Status:** berlaku. Menggantikan bagian desain di [`DESAIN.md`](./DESAIN.md) yang bertanda baseline (Epic 1-10 sebelum Revisi 6).

Dokumen ini mencatat **perubahan fisik database** yang sudah diterapkan lewat migrasi `036`-`050`:

- tabel baru Epic 4, 11, 12, 13;
- perubahan tabel lama Epic 1-10 yang terkena PRD Revisi 6;
- matriks RBAC kanonik (76 permission, 184 grant) plus tambahan `permission_letter.view_all` (total 77 permission / 185 grant).

Sumber kebenaran requirement: folder `prd epic baru` (`PRD_Epic01`-`PRD_Epic14`).

---

## 1. Prinsip Revisi 6

| Topik | Keputusan |
|---|---|
| Kelas dinonaktifkan | Hanya `classes.is_active = false`. Semua data (siswa, wali kelas, jadwal, absensi, riwayat) **tetap utuh**. Tidak ada pencabutan otomatis role wali/siswa dan tidak ada hapus data. |
| Kelas dihapus permanen | Hanya boleh bila belum dipakai FK (`students.class_id`, `schedules.class_id`, `student_attendances.class_id`, `leave_requests.class_id`, `permission_letters.class_id`, `activity_attendances.class_id` -> `RESTRICT`). |
| Audit | `activity_logs` tanpa FK ke target. Snapshot tidak boleh memuat `password_hash`, `google_id`, token, atau OTP. |
| NISN | Satu sumber: `students.nisn`. `users.nisn` dihapus. |
| Snapshot historis | `student_attendances.class_id`/`academic_year_id` dipertahankan untuk rekap. |
| Nama permission | Mengikuti PRD Revisi 6 (lihat Bagian 7). |

---

## 2. Peta migrasi

| File | Isi |
|---|---|
| `036_epic1_epic2_account_revision6.sql` | Hapus `users.nisn` + trigger NISN; rename `inactive_reason` -> `deactivation_reason`; tambah `users.archived`; CHECK status. |
| `037_epic3_master_data_revision6.sql` | `students.class_unassigned_at`; posisi `wakil_ketua`; NIP unik; partial unique wali kelas aktif; `academic_years.semester smallint`; trigger reset Siswa Inti. |
| `038_epic4_schedule_calendar.sql` | `schedule_templates`, `school_holidays`, `school_activities`, `school_activity_classes`; reshape `schedules`. |
| `039_epic5_6_7_operational.sql` | Absensi siswa (`created_by`/`updated_by`), izin, surat, alpha, kehadiran guru, jurnal, pengingat jurnal. |
| `040_epic8_activity_attendance.sql` | `activity_attendances` berbasis `school_activity_id` + snapshot `class_id`. |
| `041_epic10_migration_history.sql` | Rename kolom riwayat migrasi + `from_semester`/`to_semester`/`notes`; hapus `status`. |
| `042_epic11_export_jobs.sql` | Tabel `export_jobs`. |
| `043_epic12_notifications.sql` | Tabel `notifications`. |
| `044_epic13_activity_logs.sql` | `activity_logs` kanonik + idempotency. |
| `045_permissions_revision6.sql` | 76 permission + 184 grant kanonik. |
| `046_cleanup_revision6_functions.sql` | Bersihkan fungsi yang masih menyentuh kolom lama. |
| `047_students_class_unassigned_insert.sql` | `class_unassigned_at` diisi juga saat INSERT siswa tanpa kelas. |
| `048_dummy_accounts.sql` | 7 akun dummy (satu per role) + kelas/mapel demo untuk API testing. |
| `050_permission_letter_view_all.sql` | Permission `permission_letter.view_all` + grant `waka_kurikulum`. |

Semua file idempotent, ASCII-only, dan dibungkus `BEGIN`/`COMMIT`.

---

## 3. ERD Revisi 6

```mermaid
erDiagram
    users ||--o{ user_roles : "multi-role"
    roles ||--o{ user_roles : "dipegang"
    roles ||--o{ role_permissions : "izin"
    permissions ||--o{ role_permissions : "dipakai"
    users ||--o| students : "profil siswa"
    users ||--o| teachers : "profil guru"
    users ||--o{ classes : "wali kelas"
    academic_years ||--o{ classes : "tahun ajaran"
    academic_years ||--o{ schedule_templates : "pola semester"
    classes ||--o{ students : "kelas saat ini"
    classes ||--o{ schedule_templates : "pola kelas"
    subjects ||--o{ schedule_templates : "mapel pola"
    teachers ||--o{ schedule_templates : "guru pola"
    schedule_templates ||--o{ schedules : "generate"
    school_activities ||--o{ school_activity_classes : "peserta"
    classes ||--o{ school_activity_classes : "kelas peserta"
    school_activities ||--o{ schedules : "jadwal kegiatan"
    school_holidays }o--|| academic_years : "kalender"
    classes ||--o{ schedules : "jadwal harian"
    subjects ||--o{ schedules : "mapel"
    teachers ||--o{ schedules : "pengampu"
    schedules ||--o| teacher_attendances : "kehadiran guru"
    teachers ||--o{ teacher_attendances : "terjadwal/terkonfirmasi"
    schedules ||--o{ student_attendances : "absensi siswa"
    students ||--o{ student_attendances : "dinilai"
    students ||--o{ leave_requests : "izin/sakit"
    students ||--o{ permission_letters : "surat"
    students ||--o{ alpha_warning_logs : "peringatan alpha"
    schedules ||--o{ teaching_journals : "jurnal"
    schedules ||--o| journal_reminder_logs : "pengingat"
    school_activities ||--o{ activity_attendances : "absensi kegiatan"
    classes ||--o{ activity_attendances : "snapshot kelas"
    students ||--o{ activity_attendances : "peserta"
    academic_years ||--o{ academic_year_migrations : "asal"
    academic_years ||--o{ academic_year_migrations : "tujuan"
    users ||--o{ academic_year_migrations : "pelaksana"
    users ||--o{ export_jobs : "peminta"
    users ||--o{ notifications : "penerima"
    users ||--o{ activity_logs : "aktor"
```

---

## 4. Tabel baru Epic 4 — jadwal, kalender, kegiatan

### `schedule_templates`
Pola jadwal mingguan per semester; sumber generate `schedules` harian.

| Kolom | Tipe | Aturan |
|---|---|---|
| `id` | bigint identity | PK |
| `academic_year_id` | bigint | NOT NULL, FK `academic_years` RESTRICT |
| `semester` | smallint | NOT NULL, CHECK `IN (1,2)` |
| `day_of_week` | smallint | NOT NULL, CHECK `1..6` (1=Senin, 6=Sabtu) |
| `start_time`, `end_time` | time | NOT NULL, CHECK `end_time > start_time` |
| `class_id` | bigint | NOT NULL, FK `classes` RESTRICT |
| `subject_id` | bigint | NOT NULL, FK `subjects` RESTRICT |
| `teacher_id` | bigint | NOT NULL, FK `teachers` RESTRICT |
| `is_active` | boolean | NOT NULL DEFAULT true |
| `updated_at` | timestamptz | NOT NULL, trigger `fn_set_updated_at` |

Constraint: `UNIQUE(class_id, day_of_week, start_time)` mencegah dua slot kelas pada jam mulai yang sama.
Index: `(academic_year_id, semester, day_of_week, is_active)`, `(class_id)`, `(teacher_id)`.

### `school_holidays`
Hari libur nasional/sekolah; menghentikan cron ketidakhadiran dan menolak pengajuan izin pada tanggal libur.

| Kolom | Tipe | Aturan |
|---|---|---|
| `id` | bigint identity | PK |
| `date` | date | NOT NULL, UNIQUE |
| `name` | varchar(150) | NOT NULL, tidak kosong |
| `source` | varchar(10) | NOT NULL, CHECK `nasional|sekolah` |
| `is_active` | boolean | NOT NULL DEFAULT true |
| `created_by` | bigint | FK `users` SET NULL |
| `updated_at` | timestamptz | NOT NULL |

### `school_activities`
Kegiatan sekolah terpusat lintas kelas.

| Kolom | Tipe | Aturan |
|---|---|---|
| `id` | bigint identity | PK |
| `date` | date | NOT NULL |
| `name` | varchar(150) | NOT NULL, tidak kosong |
| `start_time`, `end_time` | time | NOT NULL, CHECK `end_time > start_time` |
| `created_by` | bigint | FK `users` SET NULL |
| `updated_at` | timestamptz | NOT NULL |

### `school_activity_classes`
Kelas peserta kegiatan.

| Kolom | Tipe | Aturan |
|---|---|---|
| `school_activity_id` | bigint | PK, FK `school_activities` CASCADE |
| `class_id` | bigint | PK, FK `classes` RESTRICT |

---

## 5. Tabel baru Epic 11, 12, 13

### `export_jobs` (Epic 11)
Job export asinkron lintas Epic 5/6/7/8/11.

| Kolom | Tipe | Aturan |
|---|---|---|
| `id` | bigint identity | PK |
| `requested_by_user_id` | bigint | FK `users` SET NULL |
| `scope` | varchar(40) | NOT NULL, CHECK `dashboard_admin`, `guru_self`, `wali_kelas_self`, `student_attendance`, `teacher_attendance`, `teaching_journal`, `school_activity_attendance` |
| `platform_scope` | varchar(10) | NOT NULL, CHECK `web_only|all` |
| `filters` | jsonb | NOT NULL DEFAULT `{}` |
| `status` | varchar(12) | NOT NULL DEFAULT `pending`, CHECK `pending|processing|completed|failed` |
| `file_url` | varchar(500) | wajib saat `completed` |
| `error_message` | text | wajib saat `failed` |
| `expires_at` | timestamptz | masa berlaku file |
| `created_at`, `completed_at` | timestamptz | |

Index: `(requested_by_user_id, created_at DESC)`, `(status, expires_at)`.

### `notifications` (Epic 12)
Notifikasi in-app per penerima.

| Kolom | Tipe | Aturan |
|---|---|---|
| `id` | uuid | PK, DEFAULT `gen_random_uuid()` |
| `user_id` | bigint | NOT NULL, FK `users` CASCADE |
| `type` | varchar(40) | NOT NULL, CHECK 11 tipe kanonik |
| `title` | varchar(200) | NOT NULL |
| `message` | text | NOT NULL |
| `link_url` | varchar(500) | opsional |
| `metadata` | jsonb | konteks (`job_id`, `schedule_id`, `student_id`, ...) |
| `idempotency_key` | varchar(200) | NOT NULL, UNIQUE |
| `is_read`, `read_at` | boolean, timestamptz | konsisten: belum baca = `read_at NULL` |
| `created_at` | timestamptz | NOT NULL |

Tipe: `JOURNAL_REMINDER`, `ALPHA_WARNING`, `SCHEDULE_TO_ACTIVITY`, `ACTIVITY_CANCELLED`, `LEAVE_REQUEST_APPROVED`, `LEAVE_REQUEST_REJECTED`, `CLASS_INVITE`, `SISWA_INTI_ASSIGNED`, `SISWA_INTI_REVOKED`, `EXPORT_COMPLETED`, `EXPORT_FAILED`.

Index: `(user_id, is_read, created_at DESC)`, `(created_at DESC)`.

### `activity_logs` (Epic 13, kanonik)
Audit trail append-only lintas Epic 2-12.

| Kolom | Tipe | Aturan |
|---|---|---|
| `id` | bigint identity | PK |
| `actor_user_id` | bigint | FK `users` SET NULL |
| `is_system_actor` | boolean | NOT NULL DEFAULT false |
| `actor_name_snapshot` | varchar(150) | NOT NULL; `'Sistem'` bila aktor sistem |
| `actor_role_snapshot` | varchar(150) | opsional |
| `event_code` | varchar(80) | NOT NULL |
| `epic_source` | varchar(40) | NOT NULL, CHECK 11 kategori |
| `target_description` | varchar(255) | NOT NULL; deskripsi target, **tanpa FK** |
| `payload` | jsonb | detail event aman |
| `idempotency_key` | varchar(200) | NOT NULL, UNIQUE |
| `created_at` | timestamptz | NOT NULL |

`epic_source`: `akun_role`, `data_master`, `jadwal_kegiatan`, `absensi_siswa`, `kehadiran_guru`, `jurnal_mengajar`, `absensi_kegiatan`, `kelas_wali_kelas`, `migrasi_tahun_ajaran`, `rekap_export`, `notifikasi`.

CHECK `ck_activity_logs_system_actor`: bila `is_system_actor = true`, maka `actor_user_id NULL`, `actor_name_snapshot = 'Sistem'`, `actor_role_snapshot NULL`.

Index: `(actor_user_id, created_at DESC)`, `(event_code, created_at DESC)`, `(epic_source, created_at DESC)`, `(created_at DESC)`, unique `(idempotency_key)`.

---

## 6. Perubahan tabel lama

### 6.1. Epic 1/2 — `users`
| Perubahan | Detail |
|---|---|
| Hapus `nisn` | NISN hanya di `students.nisn`. Trigger sinkron dua arah dihapus. |
| Rename `inactive_reason` -> `deactivation_reason` | Nilai: `graduated`, `transferred`, `no_class_30d`, `manual_admin`. `other` dimigrasikan ke `manual_admin`. |
| Tambah `archived` | boolean NOT NULL DEFAULT false. |
| CHECK status | Aktif: `deactivation_reason`, `deactivated_at`, `archived_at` NULL dan `archived = false`. Nonaktif: alasan + `deactivated_at` wajib. Arsip: hanya nonaktif `graduated` + `archived_at` terisi. |
| Index | `(is_active, deactivation_reason, archived, deactivated_at)`, partial `(archived) WHERE archived`. |

### 6.2. Epic 3 — `students`, `teachers`, `classes`, `academic_years`
| Tabel | Perubahan |
|---|---|
| `students` | Tambah `class_unassigned_at`; backfill dari `updated_at` untuk `class_id IS NULL`; partial index `WHERE class_id IS NULL`. Posisi `wakil_ketua_kelas` -> `wakil_ketua`. Trigger `fn_students_clear_siswa_inti` kini juga mengisi `class_unassigned_at` saat kelas dikosongkan dan mengosongkannya saat siswa masuk kelas. Sejak `047`, trigger juga berjalan saat INSERT: siswa baru tanpa kelas langsung mendapat `class_unassigned_at = now()`. |
| `teachers` | `nip` kini **UNIQUE** (`uq_teachers_nip`). |
| `classes` | FK `wali_kelas_user_id` menjadi `ON DELETE RESTRICT`. Unique wali kelas menjadi **partial** `WHERE is_active = true` sehingga staf boleh memegang kelas aktif lain setelah kelas lama dinonaktifkan. |
| `academic_years` | `active_semester varchar` -> `semester smallint` CHECK `(1,2)`. |

### 6.3. Epic 4 — `schedules`
| Lama | Baru |
|---|---|
| `schedule_date` | `date` |
| `schedule_type` | `type` |
| `activity_name` | dihapus (nama kegiatan ada di `school_activities.name`) |
| `version` | dihapus (optimistic locking memakai `updated_at`) |
| — | `template_id` FK `schedule_templates` SET NULL |
| — | `school_activity_id` FK `school_activities` SET NULL |

CHECK baru `ck_schedules_activity_link`: `pelajaran` tanpa `school_activity_id`; `kegiatan` wajib `school_activity_id`.
`subject_id` dan `teacher_id` tetap NOT NULL (termasuk kegiatan) agar jurnal tetap punya mapel/guru.
Exclusion constraint & unique slot kelas/guru tetap berlaku dan otomatis mengikuti rename kolom.

### 6.4. Epic 5 — absensi, izin, surat, alpha
| Tabel | Perubahan |
|---|---|
| `student_attendances` | `recorded_by` -> `created_by` (immutable); tambah `updated_by` NOT NULL FK RESTRICT; `version` dihapus. `source`: `manual_guru`, `fallback_wali_kelas`, `auto_from_leave_request`, `manual_edit`. Snapshot `class_id`/`academic_year_id` tetap. |
| `leave_requests` | Tambah `updated_at`. Unique penuh `(student_id, date)` diganti **partial unique** `(student_id, date) WHERE status IN ('draft','disetujui')` sehingga pengajuan baru boleh setelah ditolak. FK `reviewed_by` RESTRICT. |
| `permission_letters` | Tambah `class_id` (snapshot, NOT NULL) + `letter_date` NOT NULL. `note` -> text. Index `(class_id, letter_date)` dan `(uploaded_by, letter_date)`. |
| `alpha_warning_logs` | Hapus `alpha_days`. Unique `(student_id, academic_year_id, threshold)` sesuai PRD Revisi 6. |

### 6.5. Epic 6 — `teacher_attendances`
| Kolom | Detail |
|---|---|
| `scheduled_teacher_id` | NOT NULL, FK `teachers` RESTRICT; snapshot dari `schedules.teacher_id`. |
| `is_self_confirmed` | boolean DEFAULT false; audit generator QR adalah guru yang sama. |
| `corrected_by_user_id` | FK `users` RESTRICT. |
| `correction_reason` | text; wajib bila `confirmation_method = 'manual_correction'`. |
| `confirmation_method` | `qr_scan`, `kode_cadangan`, `manual_correction` (`koreksi_admin` dimigrasikan). |

CHECK `ck_teacher_attendances_confirmed` mengikat status:
- `hadir`: `confirmed_teacher_id = scheduled_teacher_id`, `confirmed_at` & method terisi.
- `guru_pengganti`: `confirmed_teacher_id <> scheduled_teacher_id`, `confirmed_at` & method terisi.
- `tidak_hadir`: `confirmed_teacher_id`, `confirmed_at`, `confirmation_method` semuanya NULL.

Trigger `fn_teacher_attendances_guard` menetapkan snapshot guru, menolak jadwal non-pelajaran, dan menormalkan status.

### 6.6. Epic 7 — jurnal
| Tabel | Perubahan |
|---|---|
| `teaching_journals` | `materi` -> text. Tambah `filled_by_teacher_id` (FK teachers RESTRICT), `corrected_by_user_id` (FK users RESTRICT), `corrected_at`, `correction_reason`. |
| `journal_reminder_logs` | Tambah `target_teacher_id` NOT NULL (FK teachers RESTRICT). FK `schedule_id` berubah dari CASCADE menjadi **RESTRICT** (log pengingat tidak lagi disposable). Unique `(schedule_id)` tetap. |

### 6.7. Epic 8 — `activity_attendances`
| Lama | Baru |
|---|---|
| `schedule_id` | dihapus |
| `recorded_by_user_id` | rename `recorded_by`, NOT NULL, FK RESTRICT |
| — | `school_activity_id` NOT NULL FK RESTRICT |
| — | `class_id` NOT NULL FK RESTRICT (snapshot kelas peserta) |
| — | `correction_reason` text, wajib saat `source = 'manual_correction'` |

Unique: `(school_activity_id, class_id, student_id)`.
Index: `(school_activity_id, class_id)`, `(class_id, school_activity_id)`, `(source)`, `(student_id)`.

### 6.8. Epic 10 — `academic_year_migrations`
| Lama | Baru |
|---|---|
| `migration_type` | `type` (`next_semester|grade_promotion`) |
| `academic_year_from_id` | `from_academic_year_id` |
| `academic_year_to_id` | `to_academic_year_id` |
| `students_promoted_count` | `promoted_students_count` |
| `students_graduated_count` | `graduated_students_count` |
| `classes_created_count` | `created_classes_count` |
| `status` | dihapus (pengunci proses ada di aplikasi/transaksi) |
| — | `from_semester`, `to_semester` smallint NOT NULL |
| — | `notes` jsonb |

FK `executed_by_user_id` kini NOT NULL + RESTRICT (riwayat audit tidak boleh kehilangan pelaku).
CHECK pasangan: `next_semester` tanpa `to_academic_year_id`; `grade_promotion` wajib `to_academic_year_id`.

---

## 7. Matriks permission kanonik (77 permission / 185 grant)

Format: `permission` -> role penerima.

### Akun & role
| Permission | Role |
|---|---|
| `account.view` | admin |
| `account.create` | admin |
| `account.update` | admin |
| `account.set_status` | admin |
| `account.delete` | admin |
| `role.assign` | admin |

### Master data
| Permission | Role |
|---|---|
| `student.view` | admin, waka_kurikulum, waka_kesiswaan, wali_kelas |
| `student.update` | admin, waka_kurikulum |
| `teacher.view` | admin, waka_kurikulum |
| `teacher.create` | admin, waka_kurikulum |
| `teacher.update` | admin, waka_kurikulum |
| `class.view` | semua role |
| `class.create` | admin, waka_kurikulum |
| `class.update` | admin, waka_kurikulum |
| `class.delete` | admin, waka_kurikulum |
| `subject.view` | admin, waka_kurikulum, guru_mapel |
| `subject.create` | admin, waka_kurikulum |
| `subject.update` | admin, waka_kurikulum |
| `subject.delete` | admin, waka_kurikulum |
| `academic_year.view` | admin, waka_kurikulum |
| `academic_year.create` | admin |
| `academic_year.update` | admin |
| `academic_year.delete` | admin |
| `academic_year.migrate` | waka_kurikulum |
| `academic_year.view_migration_history` | admin, waka_kurikulum |

### Jadwal & kalender
| Permission | Role |
|---|---|
| `schedule_template.view` | admin, waka_kurikulum |
| `schedule_template.import` | admin |
| `schedule_template.manage` | admin, waka_kurikulum |
| `schedule.view` | semua role |
| `schedule.update` | admin, waka_kurikulum |
| `schedule.delete` | admin |
| `school_holiday.view` | semua role |
| `school_holiday.manage` | admin, waka_kurikulum |
| `school_activity.view` | semua role |
| `school_activity.manage` | admin, waka_kurikulum |

### Absensi siswa, izin, surat
| Permission | Role |
|---|---|
| `attendance.input` | guru_mapel |
| `attendance.input_fallback` | wali_kelas |
| `attendance.edit` | admin, waka_kurikulum, wali_kelas, guru_mapel |
| `attendance.view` | semua role |
| `attendance.recap` | admin, waka_kurikulum, waka_kesiswaan, guru_mapel, wali_kelas |
| `attendance.export` | admin, waka_kurikulum, waka_kesiswaan, guru_mapel, wali_kelas |
| `leave_request.submit` | siswa, siswa_inti |
| `leave_request.view` | siswa, siswa_inti, wali_kelas |
| `leave_request.review` | wali_kelas |
| `leave_request.view_class_summary` | siswa, siswa_inti, wali_kelas |
| `permission_letter.upload` | siswa_inti |
| `permission_letter.view` | admin, waka_kurikulum, waka_kesiswaan, guru_mapel, wali_kelas, siswa_inti |
| `permission_letter.view_all` | waka_kurikulum |

Catatan: `permission_letter.view_all` adalah tambahan di luar daftar permission PRD Revisi 6 (ditambahkan via `050` untuk kebutuhan akses lintas kelas Waka Kurikulum).

### Kehadiran guru
| Permission | Role |
|---|---|
| `teacher_attendance.generate_qr` | siswa_inti, wali_kelas |
| `teacher_attendance.confirm` | guru_mapel |
| `teacher_attendance.view` | admin, waka_kurikulum, guru_mapel |
| `teacher_attendance.annotate` | admin, waka_kurikulum |
| `teacher_attendance.correct` | admin, waka_kurikulum |
| `teacher_attendance.export` | admin, waka_kurikulum, guru_mapel |

### Jurnal mengajar
| Permission | Role |
|---|---|
| `journal.fill` | guru_mapel |
| `journal.view_own` | guru_mapel |
| `journal.view_all` | admin, waka_kurikulum |
| `journal.correct` | admin |

### Absensi kegiatan
| Permission | Role |
|---|---|
| `activity_attendance.view_participants` | admin, waka_kurikulum, waka_kesiswaan, wali_kelas |
| `activity_attendance.input` | wali_kelas |
| `activity_attendance.view_class` | wali_kelas |
| `activity_attendance.export_class` | wali_kelas |
| `activity_attendance.view_all` | admin, waka_kurikulum, waka_kesiswaan |
| `activity_attendance.correct` | admin, waka_kurikulum |

### Kelas & siswa inti
| Permission | Role |
|---|---|
| `homeroom.assign` | admin |
| `homeroom.view` | admin, waka_kurikulum, waka_kesiswaan |
| `class_member.invite` | wali_kelas |
| `siswa_inti.assign` | wali_kelas |
| `class_member.view` | wali_kelas, siswa_inti, siswa |

### Rekap & export (Epic 11)
| Permission | Role |
|---|---|
| `report.view_all` | admin, waka_kurikulum |
| `report.view_kesiswaan` | waka_kesiswaan |
| `report.export` | admin, waka_kurikulum, waka_kesiswaan, guru_mapel, wali_kelas |
| `report.view_self` | guru_mapel |
| `report.view_class` | wali_kelas |

### Notifikasi & log
| Permission | Role |
|---|---|
| `notification.view` | semua role |
| `notification.mark_read` | semua role |
| `activity_log.view` | admin |

Catatan:

- `staff_summary.*` pada Epic 14 **bukan permission**; itu field response `GET /dashboard/summary` yang difilter per role.
- Cakupan data (kelas sendiri, jadwal sendiri, hari yang sama) tetap divalidasi Backend, bukan oleh tabel RBAC.

---

## 8. Trigger & fungsi aktif

| Trigger | Fungsi |
|---|---|
| `trg_users_normalize` | lowercase/trim `email`, trim `username`. Tidak lagi menyentuh NISN. |
| `trg_users_updated_at` | set `updated_at`. |
| `trg_*_updated_at` (academic_years, subjects, teachers, classes, students, schedules, schedule_templates, school_holidays, school_activities, teacher_attendances, student_attendances, alpha_daily_summaries, teaching_journals, activity_attendances) | set `updated_at` via `fn_set_updated_at`. |
| `trg_students_clear_siswa_inti` | saat `class_id` berubah: isi/kosongkan `class_unassigned_at`, kosongkan `siswa_inti_position`, cabut role `siswa_inti`. |
| `trg_teacher_attendances_guard` | tolak jadwal non-pelajaran; isi `scheduled_teacher_id`; normalisasi status `hadir`/`guru_pengganti`/`tidak_hadir`. |
| `trg_student_attendances_guard` | tolak jadwal non-pelajaran; isi snapshot kelas/tahun; kunci snapshot saat UPDATE. |
| `trg_teaching_journals_keep_filled_at` | kunci `filled_at` pada UPDATE. |

Fungsi yang dihapus: `fn_sync_students_users_nisn`, `fn_schedules_bump_version`, `fn_bump_version`, `fn_activity_attendances_guard`.

---

## 9. Verifikasi cepat

```sql
-- Jumlah objek
SELECT count(*) FROM information_schema.tables
 WHERE table_schema='public' AND table_type='BASE TABLE';          -- 31
SELECT count(*) FROM permissions;                                   -- 77
SELECT count(*) FROM role_permissions;                              -- 185

-- Tabel baru Revisi 6
SELECT table_name FROM information_schema.tables
 WHERE table_schema='public'
   AND table_name IN ('schedule_templates','school_holidays',
                      'school_activities','school_activity_classes',
                      'export_jobs','notifications');

-- Kolom lama harus sudah tidak ada
SELECT table_name, column_name
  FROM information_schema.columns
 WHERE table_schema='public'
   AND ((table_name='users' AND column_name='nisn')
     OR (table_name='users' AND column_name='inactive_reason')
     OR (table_name='schedules' AND column_name IN ('schedule_date','schedule_type','activity_name','version'))
     OR (table_name='academic_years' AND column_name='active_semester'));
```

---

## 10. Akun dummy (API testing)

Migrasi `048_dummy_accounts.sql` menanam 7 akun demo, satu akun per role. Password semua akun: **`12345`**. Domain `@example.com` reserved (RFC 2606), jadi OTP/email uji tidak masuk inbox orang sungguhan.

| Email | Username | Role | Profil pendukung |
|---|---|---|---|
| `admin@example.com` | `admin` | `admin` | - |
| `waka.kurikulum@example.com` | `wakakur` | `waka_kurikulum` | - |
| `waka.kesiswaan@example.com` | `wakasis` | `waka_kesiswaan` | - |
| `guru@example.com` | `guru` | `guru_mapel` | `teachers.nip = DEMO-NIP-001`; mengampu `DEMO-MTK` |
| `wali@example.com` | `wali` | `wali_kelas` | `teachers.nip = DEMO-NIP-002`; wali kelas `X Demo` |
| `siswa.inti@example.com` | `siswainti` | `siswa_inti` | NISN `0000000001`, kelas `X Demo`, posisi `ketua_kelas` |
| `siswa@example.com` | `siswa` | `siswa` | NISN `0000000002`, kelas `X Demo` |

Data pendukung: tahun ajaran `2026/2027` (semester 1), mapel `DEMO-MTK`, kelas `X Demo` (grade 10). Tahun ajaran demo hanya diaktifkan bila belum ada tahun ajaran aktif lain.

Catatan:

- Data demo, bukan produksi. Jangan jalankan migrasi `048` di DB produksi.
- Migrasi `048` idempotent; akun yang sudah ada tidak diduplikasi dan password tidak diubah.
- Setiap akun hanya memegang satu role agar hasil uji permission tidak tercampur.
