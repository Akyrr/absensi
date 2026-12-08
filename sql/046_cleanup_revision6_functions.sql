-- =============================================================================
-- E-Absensi - 046: Pembersihan fungsi pasca Revisi 6
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\046_cleanup_revision6_functions.sql
--
-- Isi perubahan:
--   1. fn_users_normalize tidak lagi menyentuh users.nisn (kolom dihapus 036).
--   2. Hapus fn_schedules_bump_version dan fn_bump_version yang tidak terpakai
--      setelah kolom version dihapus pada 038/039.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

CREATE OR REPLACE FUNCTION fn_users_normalize() RETURNS trigger AS $$
BEGIN
    NEW.email := lower(btrim(NEW.email));
    IF NEW.username IS NOT NULL THEN
        NEW.username := btrim(NEW.username);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP FUNCTION IF EXISTS fn_schedules_bump_version();
DROP FUNCTION IF EXISTS fn_bump_version();

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT prosrc FROM pg_proc WHERE proname = 'fn_users_normalize';
-- =============================================================================
