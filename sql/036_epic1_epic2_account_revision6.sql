-- =============================================================================
-- E-Absensi - 036: Penyelarasan akun Epic 1/2 dengan PRD Utama Revisi 6
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\036_epic1_epic2_account_revision6.sql
--
-- Isi perubahan:
--   1. Hapus users.nisn (NISN hanya di students.nisn) beserta trigger sinkron.
--   2. Rename users.inactive_reason -> users.deactivation_reason + nilai baru.
--   3. Tambah users.archived boolean + CHECK konsistensi status/arsip.
--   4. Index status/arsip untuk F2.1 dan job Epic 10.
--
-- Catatan:
--   - Data lama 'other' dipetakan ke 'manual_admin'.
--   - Rename kolom otomatis memperbarui definisi CHECK/index di PostgreSQL;
--     CHECK lama tetap diganti eksplisit agar nilainya sesuai Revisi 6.
--   - File ini idempotent dan aman dijalankan berulang.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

-- 1. Hapus sinkronisasi NISN dua arah (NISN satu sumber di students.nisn).
DROP TRIGGER IF EXISTS trg_users_sync_nisn ON users;
DROP TRIGGER IF EXISTS trg_students_sync_nisn ON students;
DROP FUNCTION IF EXISTS fn_sync_students_users_nisn();

ALTER TABLE users DROP COLUMN IF EXISTS nisn;

-- 2. Rename inactive_reason -> deactivation_reason (idempotent).
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema = 'public' AND table_name = 'users'
           AND column_name = 'inactive_reason'
    ) AND NOT EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema = 'public' AND table_name = 'users'
           AND column_name = 'deactivation_reason'
    ) THEN
        ALTER TABLE users RENAME COLUMN inactive_reason TO deactivation_reason;
    END IF;
END $$;

-- Nilai lama diselaraskan ke enum Revisi 6.
UPDATE users
   SET deactivation_reason = 'manual_admin'
 WHERE deactivation_reason = 'other';

-- 3. Tambah flag arsip boolean.
ALTER TABLE users ADD COLUMN IF NOT EXISTS archived boolean NOT NULL DEFAULT false;

-- Ganti CHECK status/arsip lama dengan aturan Revisi 6.
ALTER TABLE users DROP CONSTRAINT IF EXISTS ck_users_inactive_reason;
ALTER TABLE users DROP CONSTRAINT IF EXISTS ck_users_inactive_state;
ALTER TABLE users DROP CONSTRAINT IF EXISTS ck_users_archived_state;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'users'::regclass AND conname = 'ck_users_deactivation_reason'
    ) THEN
        ALTER TABLE users ADD CONSTRAINT ck_users_deactivation_reason
            CHECK (deactivation_reason IS NULL
                   OR deactivation_reason IN ('graduated', 'transferred',
                                              'no_class_30d', 'manual_admin'));
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'users'::regclass AND conname = 'ck_users_status_consistency'
    ) THEN
        ALTER TABLE users ADD CONSTRAINT ck_users_status_consistency
            CHECK (
                (is_active = true
                 AND deactivation_reason IS NULL
                 AND deactivated_at IS NULL
                 AND archived = false
                 AND archived_at IS NULL)
                OR
                (is_active = false
                 AND deactivation_reason IS NOT NULL
                 AND deactivated_at IS NOT NULL)
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'users'::regclass AND conname = 'ck_users_archived_state'
    ) THEN
        ALTER TABLE users ADD CONSTRAINT ck_users_archived_state
            CHECK (
                archived = false
                OR (is_active = false
                    AND deactivation_reason = 'graduated'
                    AND archived_at IS NOT NULL)
            );
    END IF;
END $$;

-- 4. Index pendukung daftar akun, filter arsip, dan job Epic 10.
CREATE INDEX IF NOT EXISTS ix_users_status_archive
    ON users (is_active, deactivation_reason, archived, deactivated_at);
CREATE INDEX IF NOT EXISTS ix_users_archived_flag
    ON users (archived) WHERE archived = true;

COMMENT ON COLUMN users.deactivation_reason IS
    'Alasan penonaktifan (Epic 2/10): graduated, transferred, no_class_30d, manual_admin. NULL saat aktif.';
COMMENT ON COLUMN users.deactivated_at IS
    'Waktu akun dinonaktifkan. NULL saat aktif.';
COMMENT ON COLUMN users.archived IS
    'Flag arsip lulusan (KS-45). Hanya true bila nonaktif dengan alasan graduated dan archived_at terisi.';
COMMENT ON COLUMN users.archived_at IS
    'Waktu akun diarsipkan otomatis. NULL saat aktif atau belum diarsipkan.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT column_name FROM information_schema.columns
--    WHERE table_name = 'users' AND column_name IN
--          ('nisn','inactive_reason','deactivation_reason','archived');
--   SELECT conname FROM pg_constraint WHERE conrelid = 'users'::regclass
--    ORDER BY conname;
-- =============================================================================
