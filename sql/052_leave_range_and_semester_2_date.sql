-- =============================================================================
-- E-Absensi - 052: Kolom rentang izin/sakit & tanggal mulai semester 2
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\052_leave_range_and_semester_2_date.sql
--
-- Isi perubahan:
--   1. leave_requests: tambah end_date, start_time, end_time (semua NULL)
--      untuk pengajuan izin/sakit rentang tanggal (FP-02 & FP-03).
--   2. academic_years: tambah semester_2_start_date (NULL)
--      untuk penanda awal semester 2 (FP-04 & FP-05).
--
-- Catatan:
--   - Semua kolom nullable agar data lama tetap valid.
--   - Constraint rentang:
--       end_date IS NULL OR end_date >= date
--       start_time & end_time keduanya NULL atau keduanya terisi dengan
--       end_time > start_time.
--   - Idempotent: ADD COLUMN IF NOT EXISTS, DROP/ADD constraint.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. leave_requests: rentang tanggal & rentang waktu
-- ---------------------------------------------------------------------------
ALTER TABLE leave_requests ADD COLUMN IF NOT EXISTS end_date date;
ALTER TABLE leave_requests ADD COLUMN IF NOT EXISTS start_time time;
ALTER TABLE leave_requests ADD COLUMN IF NOT EXISTS end_time time;

ALTER TABLE leave_requests DROP CONSTRAINT IF EXISTS ck_leave_requests_end_date;
ALTER TABLE leave_requests ADD CONSTRAINT ck_leave_requests_end_date
    CHECK (end_date IS NULL OR end_date >= date);

ALTER TABLE leave_requests DROP CONSTRAINT IF EXISTS ck_leave_requests_time_range;
ALTER TABLE leave_requests ADD CONSTRAINT ck_leave_requests_time_range
    CHECK (
        (start_time IS NULL AND end_time IS NULL)
        OR
        (start_time IS NOT NULL AND end_time IS NOT NULL AND end_time > start_time)
    );

COMMENT ON COLUMN leave_requests.end_date IS
    'Tanggal selesai izin/sakit; NULL berarti hanya satu hari (tanggal = date).';
COMMENT ON COLUMN leave_requests.start_time IS
    'Jam mulai izin/sakit; NULL bila tidak memakai rentang waktu.';
COMMENT ON COLUMN leave_requests.end_time IS
    'Jam selesai izin/sakit; harus terisi bersama start_time dan lebih besar dari start_time.';

-- ---------------------------------------------------------------------------
-- 2. academic_years: tanggal mulai semester 2
-- ---------------------------------------------------------------------------
ALTER TABLE academic_years ADD COLUMN IF NOT EXISTS semester_2_start_date date;

COMMENT ON COLUMN academic_years.semester_2_start_date IS
    'Tanggal mulai semester 2 dalam tahun ajaran; NULL selama belum ditetapkan.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT column_name, data_type, is_nullable
--     FROM information_schema.columns
--    WHERE table_name = 'leave_requests'
--      AND column_name IN ('date','end_date','start_time','end_time')
--    ORDER BY ordinal_position;
--   SELECT column_name, data_type, is_nullable
--     FROM information_schema.columns
--    WHERE table_name = 'academic_years'
--      AND column_name = 'semester_2_start_date';
-- =============================================================================
