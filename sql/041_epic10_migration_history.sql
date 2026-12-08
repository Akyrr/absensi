-- =============================================================================
-- E-Absensi - 041: Riwayat migrasi tahun ajaran Epic 10 (Revisi 6)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\041_epic10_migration_history.sql
--
-- Isi perubahan:
--   1. Rename kolom ke nama kanonik Revisi 6:
--      migration_type -> type, academic_year_from_id -> from_academic_year_id,
--      academic_year_to_id -> to_academic_year_id,
--      students_promoted_count -> promoted_students_count,
--      students_graduated_count -> graduated_students_count,
--      classes_created_count -> created_classes_count.
--   2. Tambah from_semester, to_semester, notes jsonb.
--   3. Hapus status (tidak ada di PRD Revisi 6).
--   4. executed_by_user_id NOT NULL + ON DELETE RESTRICT.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema='public' AND table_name='academic_year_migrations'
                  AND column_name='migration_type')
       AND NOT EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema='public' AND table_name='academic_year_migrations'
                  AND column_name='type') THEN
        ALTER TABLE academic_year_migrations RENAME COLUMN migration_type TO type;
    END IF;

    IF EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema='public' AND table_name='academic_year_migrations'
                  AND column_name='academic_year_from_id')
       AND NOT EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema='public' AND table_name='academic_year_migrations'
                  AND column_name='from_academic_year_id') THEN
        ALTER TABLE academic_year_migrations RENAME COLUMN academic_year_from_id TO from_academic_year_id;
    END IF;

    IF EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema='public' AND table_name='academic_year_migrations'
                  AND column_name='academic_year_to_id')
       AND NOT EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema='public' AND table_name='academic_year_migrations'
                  AND column_name='to_academic_year_id') THEN
        ALTER TABLE academic_year_migrations RENAME COLUMN academic_year_to_id TO to_academic_year_id;
    END IF;

    IF EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema='public' AND table_name='academic_year_migrations'
                  AND column_name='students_promoted_count')
       AND NOT EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema='public' AND table_name='academic_year_migrations'
                  AND column_name='promoted_students_count') THEN
        ALTER TABLE academic_year_migrations RENAME COLUMN students_promoted_count TO promoted_students_count;
    END IF;

    IF EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema='public' AND table_name='academic_year_migrations'
                  AND column_name='students_graduated_count')
       AND NOT EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema='public' AND table_name='academic_year_migrations'
                  AND column_name='graduated_students_count') THEN
        ALTER TABLE academic_year_migrations RENAME COLUMN students_graduated_count TO graduated_students_count;
    END IF;

    IF EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema='public' AND table_name='academic_year_migrations'
                  AND column_name='classes_created_count')
       AND NOT EXISTS (SELECT 1 FROM information_schema.columns
                WHERE table_schema='public' AND table_name='academic_year_migrations'
                  AND column_name='created_classes_count') THEN
        ALTER TABLE academic_year_migrations RENAME COLUMN classes_created_count TO created_classes_count;
    END IF;
END $$;

ALTER TABLE academic_year_migrations DROP CONSTRAINT IF EXISTS ck_academic_year_migrations_type;
ALTER TABLE academic_year_migrations DROP CONSTRAINT IF EXISTS ck_academic_year_migrations_status;
ALTER TABLE academic_year_migrations DROP CONSTRAINT IF EXISTS ck_academic_year_migrations_counts;
ALTER TABLE academic_year_migrations DROP CONSTRAINT IF EXISTS ck_academic_year_migrations_pair;
ALTER TABLE academic_year_migrations DROP CONSTRAINT IF EXISTS fk_academic_year_migrations_from;
ALTER TABLE academic_year_migrations DROP CONSTRAINT IF EXISTS fk_academic_year_migrations_to;
ALTER TABLE academic_year_migrations DROP CONSTRAINT IF EXISTS fk_academic_year_migrations_executed_by;
DROP INDEX IF EXISTS uq_academic_year_migrations_running;

ALTER TABLE academic_year_migrations DROP COLUMN IF EXISTS status;

ALTER TABLE academic_year_migrations ADD COLUMN IF NOT EXISTS from_semester smallint;
ALTER TABLE academic_year_migrations ADD COLUMN IF NOT EXISTS to_semester smallint;
ALTER TABLE academic_year_migrations ADD COLUMN IF NOT EXISTS notes jsonb;

UPDATE academic_year_migrations m
   SET from_semester = ay.semester
  FROM academic_years ay
 WHERE ay.id = m.from_academic_year_id
   AND m.from_semester IS NULL;

UPDATE academic_year_migrations m
   SET to_semester = ay.semester
  FROM academic_years ay
 WHERE ay.id = m.to_academic_year_id
   AND m.to_semester IS NULL;

UPDATE academic_year_migrations SET from_semester = 1 WHERE from_semester IS NULL;
UPDATE academic_year_migrations SET to_semester = 1 WHERE to_semester IS NULL;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM academic_year_migrations WHERE from_semester IS NULL) THEN
        ALTER TABLE academic_year_migrations ALTER COLUMN from_semester SET NOT NULL;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM academic_year_migrations WHERE to_semester IS NULL) THEN
        ALTER TABLE academic_year_migrations ALTER COLUMN to_semester SET NOT NULL;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM academic_year_migrations WHERE executed_by_user_id IS NULL) THEN
        ALTER TABLE academic_year_migrations ALTER COLUMN executed_by_user_id SET NOT NULL;
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='academic_year_migrations'::regclass
           AND conname='ck_academic_year_migrations_type'
    ) THEN
        ALTER TABLE academic_year_migrations ADD CONSTRAINT ck_academic_year_migrations_type
            CHECK (type IN ('next_semester', 'grade_promotion'));
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='academic_year_migrations'::regclass
           AND conname='ck_academic_year_migrations_semester'
    ) THEN
        ALTER TABLE academic_year_migrations ADD CONSTRAINT ck_academic_year_migrations_semester
            CHECK (from_semester IN (1, 2) AND to_semester IN (1, 2));
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='academic_year_migrations'::regclass
           AND conname='ck_academic_year_migrations_counts'
    ) THEN
        ALTER TABLE academic_year_migrations ADD CONSTRAINT ck_academic_year_migrations_counts
            CHECK (promoted_students_count >= 0
                   AND graduated_students_count >= 0
                   AND created_classes_count >= 0);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='academic_year_migrations'::regclass
           AND conname='ck_academic_year_migrations_pair'
    ) THEN
        ALTER TABLE academic_year_migrations ADD CONSTRAINT ck_academic_year_migrations_pair
            CHECK (
                (type = 'next_semester' AND to_academic_year_id IS NULL)
                OR
                (type = 'grade_promotion' AND to_academic_year_id IS NOT NULL)
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='academic_year_migrations'::regclass
           AND conname='fk_academic_year_migrations_from'
    ) THEN
        ALTER TABLE academic_year_migrations ADD CONSTRAINT fk_academic_year_migrations_from
            FOREIGN KEY (from_academic_year_id) REFERENCES academic_years (id) ON DELETE RESTRICT;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='academic_year_migrations'::regclass
           AND conname='fk_academic_year_migrations_to'
    ) THEN
        ALTER TABLE academic_year_migrations ADD CONSTRAINT fk_academic_year_migrations_to
            FOREIGN KEY (to_academic_year_id) REFERENCES academic_years (id) ON DELETE RESTRICT;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='academic_year_migrations'::regclass
           AND conname='fk_academic_year_migrations_executed_by'
    ) THEN
        ALTER TABLE academic_year_migrations ADD CONSTRAINT fk_academic_year_migrations_executed_by
            FOREIGN KEY (executed_by_user_id) REFERENCES users (id) ON DELETE RESTRICT;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS ix_academic_year_migrations_from
    ON academic_year_migrations (from_academic_year_id);
CREATE INDEX IF NOT EXISTS ix_academic_year_migrations_to
    ON academic_year_migrations (to_academic_year_id);

COMMENT ON TABLE academic_year_migrations IS
    'Riwayat Next Semester / Naik Kelas (Epic 10). Immutable.';
COMMENT ON COLUMN academic_year_migrations.type IS
    'next_semester atau grade_promotion.';
COMMENT ON COLUMN academic_year_migrations.notes IS
    'Catatan hasil migrasi: kelas dilewati, override nama, role dicabut, cooldown.';
COMMENT ON COLUMN academic_year_migrations.executed_by_user_id IS
    'Waka Kurikulum pelaksana; riwayat audit tidak boleh kehilangan pelaku.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT column_name, data_type FROM information_schema.columns
--    WHERE table_name='academic_year_migrations' ORDER BY ordinal_position;
-- =============================================================================
