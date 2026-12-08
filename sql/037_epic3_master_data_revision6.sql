-- =============================================================================
-- E-Absensi - 037: Penyelarasan Master Data Epic 3 dengan PRD Revisi 6
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\037_epic3_master_data_revision6.sql
--
-- Isi perubahan:
--   1. students.class_unassigned_at + backfill + partial index (F10.2).
--   2. Nilai siswa_inti_position wakil_ketua_kelas -> wakil_ketua.
--   3. teachers.nip UNIQUE NOT NULL (index unik).
--   4. classes.wali_kelas_user_id -> FK RESTRICT + partial unique saat aktif.
--   5. academic_years.active_semester -> semester smallint (1/2).
--   6. Trigger reset Siswa Inti juga mengisi class_unassigned_at.
--
-- Catatan:
--   - Data uji saat ini kosong; backfill tetap ditulis agar aman untuk DB berisi.
--   - Partial unique wali kelas memungkinkan staf memegang kelas aktif lain
--     setelah kelas lama dinonaktifkan Epic 10.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

-- 1. students.class_unassigned_at
ALTER TABLE students ADD COLUMN IF NOT EXISTS class_unassigned_at timestamptz;

UPDATE students
   SET class_unassigned_at = updated_at
 WHERE class_id IS NULL
   AND class_unassigned_at IS NULL;

DROP INDEX IF EXISTS ix_students_no_class_updated;
CREATE INDEX IF NOT EXISTS ix_students_class_unassigned_at
    ON students (class_unassigned_at)
    WHERE class_id IS NULL;

-- 2. Nilai posisi Siswa Inti Revisi 6.
UPDATE students
   SET siswa_inti_position = 'wakil_ketua'
 WHERE siswa_inti_position = 'wakil_ketua_kelas';

ALTER TABLE students DROP CONSTRAINT IF EXISTS ck_students_siswa_inti_position;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'students'::regclass
           AND conname = 'ck_students_siswa_inti_position'
    ) THEN
        ALTER TABLE students ADD CONSTRAINT ck_students_siswa_inti_position
            CHECK (siswa_inti_position IS NULL
                   OR siswa_inti_position IN ('ketua_kelas', 'wakil_ketua',
                                              'sekretaris_1', 'sekretaris_2'));
    END IF;
END $$;

-- 3. teachers.nip unik.
DROP INDEX IF EXISTS ix_teachers_nip;
CREATE UNIQUE INDEX IF NOT EXISTS uq_teachers_nip ON teachers (nip);

-- 4. classes.wali_kelas_user_id: RESTRICT + partial unique saat aktif.
ALTER TABLE classes DROP CONSTRAINT IF EXISTS fk_classes_wali_kelas;
ALTER TABLE classes DROP CONSTRAINT IF EXISTS uq_classes_wali_kelas;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'classes'::regclass
           AND conname = 'fk_classes_wali_kelas'
    ) THEN
        ALTER TABLE classes ADD CONSTRAINT fk_classes_wali_kelas
            FOREIGN KEY (wali_kelas_user_id)
            REFERENCES users (id) ON DELETE RESTRICT;
    END IF;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS uq_classes_wali_kelas_active
    ON classes (wali_kelas_user_id)
    WHERE is_active = true AND wali_kelas_user_id IS NOT NULL;

-- 5. academic_years.active_semester -> semester smallint.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema = 'public' AND table_name = 'academic_years'
           AND column_name = 'active_semester'
    ) AND NOT EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema = 'public' AND table_name = 'academic_years'
           AND column_name = 'semester'
    ) THEN
        ALTER TABLE academic_years RENAME COLUMN active_semester TO semester;
    END IF;
END $$;

ALTER TABLE academic_years DROP CONSTRAINT IF EXISTS ck_academic_years_semester;

DO $$
DECLARE
    v_type text;
BEGIN
    SELECT data_type INTO v_type
      FROM information_schema.columns
     WHERE table_schema = 'public' AND table_name = 'academic_years'
       AND column_name = 'semester';

    IF v_type IS NOT NULL AND v_type <> 'smallint' THEN
        UPDATE academic_years
           SET semester = CASE semester
                              WHEN 'semester_1' THEN '1'
                              WHEN 'semester_2' THEN '2'
                              ELSE semester
                          END;
        ALTER TABLE academic_years
            ALTER COLUMN semester TYPE smallint USING semester::smallint;
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'academic_years'::regclass
           AND conname = 'ck_academic_years_semester'
    ) THEN
        ALTER TABLE academic_years ADD CONSTRAINT ck_academic_years_semester
            CHECK (semester IN (1, 2));
    END IF;
END $$;

-- 6. Trigger atomik: reset posisi + role + class_unassigned_at.
CREATE OR REPLACE FUNCTION fn_students_clear_siswa_inti() RETURNS trigger AS $$
DECLARE
    v_role_id smallint;
BEGIN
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
    BEFORE UPDATE OF class_id ON students
    FOR EACH ROW EXECUTE FUNCTION fn_students_clear_siswa_inti();

COMMENT ON COLUMN students.class_unassigned_at IS
    'Waktu siswa mulai tanpa kelas (F10.2). NOW() saat class_id menjadi NULL; NULL saat masuk kelas.';
COMMENT ON COLUMN academic_years.semester IS
    'Semester berjalan: 1 atau 2.';
COMMENT ON INDEX uq_teachers_nip IS
    'NIP guru wajib unik (F3.2).';
COMMENT ON INDEX uq_classes_wali_kelas_active IS
    'Satu akun maksimal satu kelas aktif sebagai wali kelas (Epic 9).';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT column_name, data_type FROM information_schema.columns
--    WHERE table_name = 'academic_years' AND column_name = 'semester';
--   SELECT indexname FROM pg_indexes
--    WHERE tablename IN ('teachers','classes','students') ORDER BY 1;
-- =============================================================================
