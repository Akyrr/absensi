-- =============================================================================
-- E-Absensi - 040: Absensi kegiatan sekolah terpusat (Epic 8)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\040_epic8_activity_attendance.sql
--
-- Isi perubahan:
--   1. activity_attendances pindah dari schedule_id ke school_activity_id.
--   2. Tambah class_id (snapshot), correction_reason, recorded_by NOT NULL.
--   3. Unique (school_activity_id, class_id, student_id) + CHECK koreksi.
--   4. Semua FK operasional ON DELETE RESTRICT.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

DROP TRIGGER IF EXISTS trg_activity_attendances_guard ON activity_attendances;
DROP FUNCTION IF EXISTS fn_activity_attendances_guard();

ALTER TABLE activity_attendances
    DROP CONSTRAINT IF EXISTS uq_activity_attendances_schedule_student;
ALTER TABLE activity_attendances
    DROP CONSTRAINT IF EXISTS fk_activity_attendances_schedule;
ALTER TABLE activity_attendances
    DROP CONSTRAINT IF EXISTS fk_activity_attendances_recorded_by;

ALTER TABLE activity_attendances DROP COLUMN IF EXISTS schedule_id;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema='public' AND table_name='activity_attendances'
           AND column_name='recorded_by_user_id'
    ) AND NOT EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema='public' AND table_name='activity_attendances'
           AND column_name='recorded_by'
    ) THEN
        ALTER TABLE activity_attendances RENAME COLUMN recorded_by_user_id TO recorded_by;
    END IF;
END $$;

ALTER TABLE activity_attendances ADD COLUMN IF NOT EXISTS school_activity_id bigint;
ALTER TABLE activity_attendances ADD COLUMN IF NOT EXISTS class_id bigint;
ALTER TABLE activity_attendances ADD COLUMN IF NOT EXISTS correction_reason text;

UPDATE activity_attendances a
   SET class_id = s.class_id
  FROM students s
 WHERE s.id = a.student_id
   AND a.class_id IS NULL;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema='public' AND table_name='activity_attendances'
           AND column_name='recorded_by' AND is_nullable='YES'
    ) AND NOT EXISTS (SELECT 1 FROM activity_attendances WHERE recorded_by IS NULL) THEN
        ALTER TABLE activity_attendances ALTER COLUMN recorded_by SET NOT NULL;
    END IF;

    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema='public' AND table_name='activity_attendances'
           AND column_name='school_activity_id' AND is_nullable='YES'
    ) AND NOT EXISTS (SELECT 1 FROM activity_attendances WHERE school_activity_id IS NULL) THEN
        ALTER TABLE activity_attendances ALTER COLUMN school_activity_id SET NOT NULL;
    END IF;

    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema='public' AND table_name='activity_attendances'
           AND column_name='class_id' AND is_nullable='YES'
    ) AND NOT EXISTS (SELECT 1 FROM activity_attendances WHERE class_id IS NULL) THEN
        ALTER TABLE activity_attendances ALTER COLUMN class_id SET NOT NULL;
    END IF;
END $$;

DROP INDEX IF EXISTS uq_activity_attendances_schedule_student;
CREATE UNIQUE INDEX IF NOT EXISTS uq_activity_attendances_activity_class_student
    ON activity_attendances (school_activity_id, class_id, student_id);

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='activity_attendances'::regclass
           AND conname='fk_activity_attendances_activity'
    ) THEN
        ALTER TABLE activity_attendances ADD CONSTRAINT fk_activity_attendances_activity
            FOREIGN KEY (school_activity_id)
            REFERENCES school_activities (id) ON DELETE RESTRICT;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='activity_attendances'::regclass
           AND conname='fk_activity_attendances_class'
    ) THEN
        ALTER TABLE activity_attendances ADD CONSTRAINT fk_activity_attendances_class
            FOREIGN KEY (class_id) REFERENCES classes (id) ON DELETE RESTRICT;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='activity_attendances'::regclass
           AND conname='fk_activity_attendances_recorded_by'
    ) THEN
        ALTER TABLE activity_attendances ADD CONSTRAINT fk_activity_attendances_recorded_by
            FOREIGN KEY (recorded_by) REFERENCES users (id) ON DELETE RESTRICT;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='activity_attendances'::regclass
           AND conname='ck_activity_attendances_correction_reason'
    ) THEN
        ALTER TABLE activity_attendances ADD CONSTRAINT ck_activity_attendances_correction_reason
            CHECK (source <> 'manual_correction'
                   OR (correction_reason IS NOT NULL
                       AND btrim(correction_reason) <> ''));
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS ix_activity_attendances_activity_class
    ON activity_attendances (school_activity_id, class_id);
CREATE INDEX IF NOT EXISTS ix_activity_attendances_class_activity
    ON activity_attendances (class_id, school_activity_id);

COMMENT ON TABLE activity_attendances IS
    'Absensi kegiatan sekolah per kegiatan per kelas (Epic 8).';
COMMENT ON COLUMN activity_attendances.class_id IS
    'Snapshot kelas peserta saat kegiatan berlangsung.';
COMMENT ON COLUMN activity_attendances.correction_reason IS
    'Wajib diisi saat source = manual_correction.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT column_name FROM information_schema.columns
--    WHERE table_name='activity_attendances' ORDER BY ordinal_position;
--   SELECT conname FROM pg_constraint
--    WHERE conrelid='activity_attendances'::regclass ORDER BY conname;
-- =============================================================================
