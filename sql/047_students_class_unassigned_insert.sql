-- =============================================================================
-- E-Absensi - 047: class_unassigned_at saat pendaftaran siswa (Epic 3/10 F10.2)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\047_students_class_unassigned_insert.sql
--
-- Isi perubahan:
--   1. Trigger Siswa Inti juga berjalan saat INSERT students.
--   2. Siswa baru tanpa kelas langsung mendapat class_unassigned_at = now(),
--      sehingga job F10.2 tidak melewatkan akun yang mendaftar tanpa kelas.
--   3. Siswa baru yang langsung punya kelas selalu class_unassigned_at = NULL.
--
-- Catatan:
--   - Nilai class_unassigned_at yang sudah diisi eksplisit saat INSERT
--     dipertahankan (COALESCE), tidak ditimpa.
--   - Trigger tetap mencabut posisi/role Siswa Inti hanya pada UPDATE class_id.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

CREATE OR REPLACE FUNCTION fn_students_clear_siswa_inti() RETURNS trigger AS $$
DECLARE
    v_role_id smallint;
BEGIN
    -- INSERT: tandai waktu mulai tanpa kelas untuk job F10.2.
    IF TG_OP = 'INSERT' THEN
        IF NEW.class_id IS NULL THEN
            NEW.class_unassigned_at := COALESCE(NEW.class_unassigned_at, now());
        ELSE
            NEW.class_unassigned_at := NULL;
        END IF;
        RETURN NEW;
    END IF;

    IF NEW.class_id IS DISTINCT FROM OLD.class_id THEN
        IF NEW.class_id IS NULL THEN
            NEW.class_unassigned_at := now();
        ELSE
            NEW.class_unassigned_at := NULL;
        END IF;

        IF OLD.siswa_inti_position IS NOT NULL THEN
            NEW.siswa_inti_position := NULL;

            SELECT id INTO v_role_id FROM roles WHERE name = 'siswa_inti';
            IF v_role_id IS NOT NULL THEN
                DELETE FROM user_roles
                 WHERE user_id = OLD.user_id
                   AND role_id = v_role_id;
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_students_clear_siswa_inti ON students;
CREATE TRIGGER trg_students_clear_siswa_inti
    BEFORE INSERT OR UPDATE OF class_id ON students
    FOR EACH ROW EXECUTE FUNCTION fn_students_clear_siswa_inti();

COMMENT ON COLUMN students.class_unassigned_at IS
    'Waktu siswa mulai tanpa kelas (F10.2). Diisi saat INSERT/UPDATE class_id menjadi NULL; NULL saat masuk kelas.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT tgname FROM pg_trigger
--    WHERE tgrelid = 'students'::regclass AND NOT tgisinternal;
--   -- siswa baru tanpa kelas:
--   INSERT INTO students (user_id, nisn, class_id)
--   VALUES (<user_id>, '0000000001', NULL) RETURNING class_unassigned_at;
-- =============================================================================
