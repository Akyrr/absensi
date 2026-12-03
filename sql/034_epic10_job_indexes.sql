-- =============================================================================
-- E-Absensi - 034: Index pendukung job Epic 10
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\034_epic10_job_indexes.sql
--
-- Isi perubahan:
--   1. ix_students_no_class_updated: scan F10.2 (siswa tanpa kelas).
--   2. ix_users_graduated: scan F10.3 (lulusan nonaktif siap arsip).
--   3. ix_users_not_archived: daftar akun default (belum diarsip).
--
-- Catatan:
--   - Partial index agar kecil dan tepat sasaran; tidak mengubah struktur.
--   - users.archived_at sudah ada sejak 008; tidak ada kolom archived boolean.
--
-- Idempotent: CREATE INDEX IF NOT EXISTS.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

CREATE INDEX IF NOT EXISTS ix_students_no_class_updated
    ON students (updated_at)
    WHERE class_id IS NULL;

CREATE INDEX IF NOT EXISTS ix_users_graduated
    ON users (deactivated_at)
    WHERE is_active = false AND inactive_reason = 'graduated';

CREATE INDEX IF NOT EXISTS ix_users_not_archived
    ON users (is_active)
    WHERE archived_at IS NULL;

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT indexname FROM pg_indexes
--    WHERE indexname IN ('ix_students_no_class_updated',
--                        'ix_users_graduated',
--                        'ix_users_not_archived');
-- =============================================================================
