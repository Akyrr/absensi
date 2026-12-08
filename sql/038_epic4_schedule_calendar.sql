-- =============================================================================
-- E-Absensi - 038: Jadwal pola mingguan, hari libur, kegiatan (Epic 4)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\038_epic4_schedule_calendar.sql
--
-- Isi perubahan:
--   1. Tabel schedule_templates (pola mingguan 1 semester).
--   2. Tabel school_holidays (libur nasional/sekolah).
--   3. Tabel school_activities + school_activity_classes (kegiatan terpusat).
--   4. schedules: schedule_date -> date, schedule_type -> type,
--      tambah template_id & school_activity_id, hapus activity_name/version.
--
-- Catatan:
--   - subject_id dan teacher_id tetap NOT NULL juga saat type = 'kegiatan'.
--   - Exclusion constraint lama otomatis mengikuti rename kolom.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. schedule_templates
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS schedule_templates (
    id               bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    academic_year_id bigint      NOT NULL,
    semester         smallint    NOT NULL,
    day_of_week      smallint    NOT NULL,
    start_time       time        NOT NULL,
    end_time         time        NOT NULL,
    class_id         bigint      NOT NULL,
    subject_id       bigint      NOT NULL,
    teacher_id       bigint      NOT NULL,
    is_active        boolean     NOT NULL DEFAULT true,
    updated_at       timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT ck_schedule_templates_semester CHECK (semester IN (1, 2)),
    CONSTRAINT ck_schedule_templates_day CHECK (day_of_week BETWEEN 1 AND 6),
    CONSTRAINT ck_schedule_templates_time CHECK (end_time > start_time),
    CONSTRAINT uq_schedule_templates_slot
        UNIQUE (class_id, day_of_week, start_time),
    CONSTRAINT fk_schedule_templates_year FOREIGN KEY (academic_year_id)
        REFERENCES academic_years (id) ON DELETE RESTRICT,
    CONSTRAINT fk_schedule_templates_class FOREIGN KEY (class_id)
        REFERENCES classes (id) ON DELETE RESTRICT,
    CONSTRAINT fk_schedule_templates_subject FOREIGN KEY (subject_id)
        REFERENCES subjects (id) ON DELETE RESTRICT,
    CONSTRAINT fk_schedule_templates_teacher FOREIGN KEY (teacher_id)
        REFERENCES teachers (id) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS ix_schedule_templates_year
    ON schedule_templates (academic_year_id, semester, day_of_week, is_active);
CREATE INDEX IF NOT EXISTS ix_schedule_templates_class
    ON schedule_templates (class_id);
CREATE INDEX IF NOT EXISTS ix_schedule_templates_teacher
    ON schedule_templates (teacher_id);

DROP TRIGGER IF EXISTS trg_schedule_templates_updated_at ON schedule_templates;
CREATE TRIGGER trg_schedule_templates_updated_at
    BEFORE UPDATE ON schedule_templates
    FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at();

-- ---------------------------------------------------------------------------
-- 2. school_holidays
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS school_holidays (
    id         bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    date       date        NOT NULL,
    name       varchar(150) NOT NULL,
    source     varchar(10) NOT NULL,
    is_active  boolean     NOT NULL DEFAULT true,
    created_by bigint,
    updated_at timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT uq_school_holidays_date UNIQUE (date),
    CONSTRAINT ck_school_holidays_source CHECK (source IN ('nasional', 'sekolah')),
    CONSTRAINT ck_school_holidays_name CHECK (btrim(name) <> ''),
    CONSTRAINT fk_school_holidays_created_by FOREIGN KEY (created_by)
        REFERENCES users (id) ON DELETE SET NULL
);

CREATE INDEX IF NOT EXISTS ix_school_holidays_date_active
    ON school_holidays (date, is_active);

DROP TRIGGER IF EXISTS trg_school_holidays_updated_at ON school_holidays;
CREATE TRIGGER trg_school_holidays_updated_at
    BEFORE UPDATE ON school_holidays
    FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at();

-- ---------------------------------------------------------------------------
-- 3. school_activities + school_activity_classes
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS school_activities (
    id         bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    date       date        NOT NULL,
    name       varchar(150) NOT NULL,
    start_time time        NOT NULL,
    end_time   time        NOT NULL,
    created_by bigint,
    updated_at timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT ck_school_activities_time CHECK (end_time > start_time),
    CONSTRAINT ck_school_activities_name CHECK (btrim(name) <> ''),
    CONSTRAINT fk_school_activities_created_by FOREIGN KEY (created_by)
        REFERENCES users (id) ON DELETE SET NULL
);

CREATE INDEX IF NOT EXISTS ix_school_activities_date
    ON school_activities (date);

CREATE TABLE IF NOT EXISTS school_activity_classes (
    school_activity_id bigint NOT NULL,
    class_id           bigint NOT NULL,

    CONSTRAINT pk_school_activity_classes
        PRIMARY KEY (school_activity_id, class_id),
    CONSTRAINT fk_school_activity_classes_activity FOREIGN KEY (school_activity_id)
        REFERENCES school_activities (id) ON DELETE CASCADE,
    CONSTRAINT fk_school_activity_classes_class FOREIGN KEY (class_id)
        REFERENCES classes (id) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS ix_school_activity_classes_class
    ON school_activity_classes (class_id);

DROP TRIGGER IF EXISTS trg_school_activities_updated_at ON school_activities;
CREATE TRIGGER trg_school_activities_updated_at
    BEFORE UPDATE ON school_activities
    FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at();

-- ---------------------------------------------------------------------------
-- 4. Reshape schedules
-- ---------------------------------------------------------------------------
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema = 'public' AND table_name = 'schedules'
           AND column_name = 'schedule_date'
    ) AND NOT EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema = 'public' AND table_name = 'schedules'
           AND column_name = 'date'
    ) THEN
        ALTER TABLE schedules RENAME COLUMN schedule_date TO date;
    END IF;

    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema = 'public' AND table_name = 'schedules'
           AND column_name = 'schedule_type'
    ) AND NOT EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema = 'public' AND table_name = 'schedules'
           AND column_name = 'type'
    ) THEN
        ALTER TABLE schedules RENAME COLUMN schedule_type TO type;
    END IF;
END $$;

ALTER TABLE schedules DROP CONSTRAINT IF EXISTS ck_schedules_type;
ALTER TABLE schedules DROP CONSTRAINT IF EXISTS ck_schedules_activity;

DROP TRIGGER IF EXISTS trg_schedules_bump_version ON schedules;
ALTER TABLE schedules DROP COLUMN IF EXISTS version;
ALTER TABLE schedules DROP COLUMN IF EXISTS activity_name;

ALTER TABLE schedules ADD COLUMN IF NOT EXISTS template_id bigint;
ALTER TABLE schedules ADD COLUMN IF NOT EXISTS school_activity_id bigint;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'schedules'::regclass AND conname = 'ck_schedules_type'
    ) THEN
        ALTER TABLE schedules ADD CONSTRAINT ck_schedules_type
            CHECK (type IN ('pelajaran', 'kegiatan'));
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'schedules'::regclass AND conname = 'ck_schedules_activity_link'
    ) THEN
        ALTER TABLE schedules ADD CONSTRAINT ck_schedules_activity_link
            CHECK (
                (type = 'pelajaran' AND school_activity_id IS NULL)
                OR
                (type = 'kegiatan' AND school_activity_id IS NOT NULL)
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'schedules'::regclass AND conname = 'fk_schedules_template'
    ) THEN
        ALTER TABLE schedules ADD CONSTRAINT fk_schedules_template
            FOREIGN KEY (template_id)
            REFERENCES schedule_templates (id) ON DELETE SET NULL;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'schedules'::regclass AND conname = 'fk_schedules_school_activity'
    ) THEN
        ALTER TABLE schedules ADD CONSTRAINT fk_schedules_school_activity
            FOREIGN KEY (school_activity_id)
            REFERENCES school_activities (id) ON DELETE SET NULL;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS ix_schedules_date_type_end
    ON schedules (date, type, end_time);
CREATE INDEX IF NOT EXISTS ix_schedules_subject_date
    ON schedules (subject_id, date);
CREATE INDEX IF NOT EXISTS ix_schedules_template_date
    ON schedules (template_id, date);
CREATE INDEX IF NOT EXISTS ix_schedules_school_activity
    ON schedules (school_activity_id);

COMMENT ON TABLE  schedule_templates IS
    'Pola jadwal mingguan per semester (Epic 4 F4.2). Sumber generate schedules harian.';
COMMENT ON COLUMN schedule_templates.day_of_week IS
    '1=Senin sampai 6=Sabtu.';
COMMENT ON TABLE  school_holidays IS
    'Hari libur nasional/sekolah. Libur penuh melewati cron Epic 6/7 dan menolak izin F5.6.';
COMMENT ON TABLE  school_activities IS
    'Kegiatan sekolah terpusat lintas kelas (Epic 4 F4.6).';
COMMENT ON TABLE  school_activity_classes IS
    'Kelas peserta kegiatan sekolah.';
COMMENT ON COLUMN schedules.date IS
    'Tanggal pelaksanaan jadwal harian.';
COMMENT ON COLUMN schedules.type IS
    'pelajaran atau kegiatan.';
COMMENT ON COLUMN schedules.template_id IS
    'Pola mingguan asal; NULL untuk jadwal insidental/manual.';
COMMENT ON COLUMN schedules.school_activity_id IS
    'Terisi hanya saat type = kegiatan.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT table_name FROM information_schema.tables
--    WHERE table_schema='public' AND table_name IN
--          ('schedule_templates','school_holidays','school_activities','school_activity_classes');
--   SELECT column_name FROM information_schema.columns
--    WHERE table_name='schedules' ORDER BY ordinal_position;
-- =============================================================================
