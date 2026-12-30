-- =============================================================================
-- E-Absensi - 053: Kolom leave_time pada permission_letters
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\053_permission_letter_leave_time.sql
--
-- Isi perubahan:
--   1. permission_letters: tambah leave_time (TIME NULL) untuk jam pulang
--      pada surat pulang tatib / surat dispensasi (FP-08 & FP-09).
--
-- Catatan:
--   - Kolom nullable agar data surat lama tetap valid.
--   - Idempotent: ADD COLUMN IF NOT EXISTS.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

ALTER TABLE permission_letters ADD COLUMN IF NOT EXISTS leave_time time;

COMMENT ON COLUMN permission_letters.leave_time IS
    'Jam pulang yang tercantum pada surat pulang tatib / surat dispensasi; NULL bila tidak diisi.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT column_name, data_type, is_nullable
--     FROM information_schema.columns
--    WHERE table_name = 'permission_letters'
--      AND column_name = 'leave_time';
-- =============================================================================
