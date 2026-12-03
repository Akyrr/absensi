-- =============================================================================
-- E-Absensi - 033: Tabel academic_year_migrations (Epic 10 F10.1/F10.4)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\033_academic_year_migrations.sql
--
-- Isi perubahan:
--   1. Tabel academic_year_migrations: riwayat eksekusi Next Semester /
--      Naik Kelas.
--   2. CHECK jenis migrasi, status, jumlah >= 0, dan pasangan tahun asal/tujuan.
--   3. Partial unique index: hanya satu baris berstatus running.
--   4. Index riwayat per waktu eksekusi dan per tahun ajaran.
--
-- Penyimpangan yang disengaja dari PRD:
--   - Ada kolom status ('running'/'completed'/'failed') yang tidak ada di PRD.
--     Dipakai sebagai pengunci F10.1: partial unique index menjamin hanya satu
--     proses berjalan; percobaan kedua gagal (409 MIGRATION_IN_PROGRESS).
--   - users.archived boolean TIDAK ditambahkan. users.archived_at sudah ada
--     sejak 008 dan menjadi acuan Backend Epic 2; arsip = archived_at NOT NULL.
--
-- Catatan:
--   - status default 'completed' agar baris lama/insert ringkas tetap sah.
--     Backend sebaiknya insert 'running' di awal transaksi lalu update ke
--     'completed' sebelum commit.
--   - FK tahun asal/tujuan RESTRICT: riwayat tidak boleh hilang.
--   - executed_by_user_id SET NULL bila akun pelaku dihapus.
--   - Tabel immutable untuk pemakaian normal (tanpa updated_at).
--
-- Idempotent: CREATE TABLE/INDEX IF NOT EXISTS.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE IF NOT EXISTS academic_year_migrations (
    id                       bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    migration_type           varchar(24) NOT NULL,
    status                   varchar(12) NOT NULL DEFAULT 'completed',
    academic_year_from_id    bigint      NOT NULL,
    academic_year_to_id      bigint,
    students_promoted_count  integer     NOT NULL DEFAULT 0,
    students_graduated_count integer     NOT NULL DEFAULT 0,
    classes_created_count    integer     NOT NULL DEFAULT 0,
    executed_by_user_id      bigint,
    executed_at              timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT ck_academic_year_migrations_type
        CHECK (migration_type IN ('semester_transition', 'naik_kelas')),
    CONSTRAINT ck_academic_year_migrations_status
        CHECK (status IN ('running', 'completed', 'failed')),
    CONSTRAINT ck_academic_year_migrations_counts
        CHECK (students_promoted_count >= 0
               AND students_graduated_count >= 0
               AND classes_created_count >= 0),
    CONSTRAINT ck_academic_year_migrations_pair
        CHECK (
            (migration_type = 'semester_transition'
             AND academic_year_to_id IS NULL)
            OR
            (migration_type = 'naik_kelas'
             AND academic_year_to_id IS NOT NULL)
        ),
    CONSTRAINT fk_academic_year_migrations_from FOREIGN KEY (academic_year_from_id)
        REFERENCES academic_years (id) ON DELETE RESTRICT,
    CONSTRAINT fk_academic_year_migrations_to FOREIGN KEY (academic_year_to_id)
        REFERENCES academic_years (id) ON DELETE RESTRICT,
    CONSTRAINT fk_academic_year_migrations_executed_by FOREIGN KEY (executed_by_user_id)
        REFERENCES users (id) ON DELETE SET NULL
);

-- Pengunci F10.1: maksimal satu proses migrasi berstatus running.
CREATE UNIQUE INDEX IF NOT EXISTS uq_academic_year_migrations_running
    ON academic_year_migrations (status)
    WHERE status = 'running';

CREATE INDEX IF NOT EXISTS ix_academic_year_migrations_executed_at
    ON academic_year_migrations (executed_at DESC);
CREATE INDEX IF NOT EXISTS ix_academic_year_migrations_from
    ON academic_year_migrations (academic_year_from_id);
CREATE INDEX IF NOT EXISTS ix_academic_year_migrations_to
    ON academic_year_migrations (academic_year_to_id);

COMMENT ON TABLE  academic_year_migrations IS
    'Riwayat eksekusi Next Semester / Naik Kelas (Epic 10 F10.1, dibaca F10.4). Immutable.';
COMMENT ON COLUMN academic_year_migrations.migration_type IS
    'semester_transition (Semester 1 ke 2) atau naik_kelas (dari Semester 2).';
COMMENT ON COLUMN academic_year_migrations.status IS
    'running = proses berjalan (pengunci tunggal), completed = selesai, failed = gagal.';
COMMENT ON COLUMN academic_year_migrations.academic_year_to_id IS
    'Tahun ajaran baru; wajib untuk naik_kelas, NULL untuk semester_transition.';
COMMENT ON COLUMN academic_year_migrations.executed_by_user_id IS
    'Waka Kurikulum pelaksana; SET NULL bila akun dihapus.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT count(*) FROM academic_year_migrations;          -- 0
--   SELECT conname FROM pg_constraint
--    WHERE conrelid = 'academic_year_migrations'::regclass ORDER BY conname;
--   SELECT indexname FROM pg_indexes
--    WHERE tablename = 'academic_year_migrations';
-- =============================================================================
