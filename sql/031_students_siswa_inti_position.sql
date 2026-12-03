-- =============================================================================
-- E-Absensi - 031: Posisi Siswa Inti per siswa (Epic 9 F9.4)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\031_students_siswa_inti_position.sql
--
-- Isi perubahan:
--   1. students.siswa_inti_position (nullable): ketua_kelas,
--      wakil_ketua_kelas, sekretaris_1, sekretaris_2.
--   2. CHECK posisi hanya terisi bila class_id terisi.
--   3. Partial unique index (class_id, siswa_inti_position): satu pemegang
--      per posisi per kelas.
--   4. Trigger E1: saat class_id berubah/dikosongkan, posisi dikosongkan dan
--      role siswa_inti dicabut dari user_roles.
--
-- Catatan:
--   - Satu siswa hanya punya satu kolom posisi, jadi otomatis maksimal satu
--     posisi. Posisi di kelas lain tidak relevan karena class_id hanya satu.
--   - Trigger E1 menutup jalur Epic 3 F3.1 (Admin mengosongkan/mengubah kelas)
--     tanpa bergantung pada kode Epic 9. Baris user_roles dihapus langsung.
--   - Sinkronisasi role saat F9.4 menetapkan posisi tetap dilakukan Backend
--     dalam transaksi yang sama; trigger hanya menangani pencabutan domino.
--
-- Idempotent: ADD COLUMN IF NOT EXISTS, DROP/ADD CONSTRAINT,
-- CREATE UNIQUE INDEX IF NOT EXISTS, CREATE OR REPLACE FUNCTION,
-- DROP TRIGGER IF EXISTS.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

ALTER TABLE students
    ADD COLUMN IF NOT EXISTS siswa_inti_position varchar(30);

ALTER TABLE students
    DROP CONSTRAINT IF EXISTS ck_students_siswa_inti_position;

ALTER TABLE students
    ADD CONSTRAINT ck_students_siswa_inti_position
    CHECK (siswa_inti_position IS NULL
           OR siswa_inti_position IN ('ketua_kelas', 'wakil_ketua_kelas',
                                      'sekretaris_1', 'sekretaris_2'));

ALTER TABLE students
    DROP CONSTRAINT IF EXISTS ck_students_siswa_inti_requires_class;

ALTER TABLE students
    ADD CONSTRAINT ck_students_siswa_inti_requires_class
    CHECK (siswa_inti_position IS NULL OR class_id IS NOT NULL);

CREATE UNIQUE INDEX IF NOT EXISTS uq_students_class_siswa_inti
    ON students (class_id, siswa_inti_position)
    WHERE siswa_inti_position IS NOT NULL;

-- Bila keanggotaan kelas berakhir (class_id berubah atau menjadi NULL),
-- jabatan Siswa Inti tidak lagi sah. Posisi dikosongkan dan role siswa_inti
-- dicabut agar otorisasi real-time Epic 2 konsisten.
CREATE OR REPLACE FUNCTION fn_students_clear_siswa_inti() RETURNS trigger AS $$
DECLARE
    v_role_id smallint;
BEGIN
    IF OLD.siswa_inti_position IS NOT NULL
       AND NEW.class_id IS DISTINCT FROM OLD.class_id THEN
        NEW.siswa_inti_position := NULL;

        SELECT id INTO v_role_id FROM roles WHERE name = 'siswa_inti';
        IF v_role_id IS NOT NULL THEN
            DELETE FROM user_roles
             WHERE user_id = OLD.user_id
               AND role_id = v_role_id;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_students_clear_siswa_inti ON students;
CREATE TRIGGER trg_students_clear_siswa_inti
    BEFORE UPDATE OF class_id ON students
    FOR EACH ROW EXECUTE FUNCTION fn_students_clear_siswa_inti();

COMMENT ON COLUMN students.siswa_inti_position IS
    'Posisi Siswa Inti (Epic 9 F9.4): ketua_kelas, wakil_ketua_kelas, sekretaris_1, atau sekretaris_2. NULL = bukan Siswa Inti. Otomatis dikosongkan saat class_id berubah.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT column_name, data_type FROM information_schema.columns
--    WHERE table_name = 'students' AND column_name = 'siswa_inti_position';
--   SELECT indexdef FROM pg_indexes WHERE indexname = 'uq_students_class_siswa_inti';
--   SELECT tgname FROM pg_trigger
--    WHERE tgrelid = 'students'::regclass AND NOT tgisinternal;
-- =============================================================================
