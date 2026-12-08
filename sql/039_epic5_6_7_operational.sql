-- =============================================================================
-- E-Absensi - 039: Penyelarasan operasional Epic 5, 6, dan 7
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\039_epic5_6_7_operational.sql
--
-- Isi perubahan:
--   1. student_attendances: created_by/updated_by, source Revisi 6.
--   2. leave_requests: updated_at + partial unique status aktif.
--   3. permission_letters: class_id + letter_date.
--   4. alpha_warning_logs: unique per ambang, tanpa alpha_days.
--   5. teacher_attendances: scheduled_teacher_id, self-confirm, koreksi.
--   6. teaching_journals: filled_by/corrected_by + correction_reason.
--   7. journal_reminder_logs: target_teacher_id.
--
-- Catatan:
--   - Snapshot class_id/academic_year_id pada student_attendances
--     dipertahankan untuk kebutuhan rekap historis.
--   - Semua FK operasional diubah/dibuat ON DELETE RESTRICT.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. student_attendances
-- ---------------------------------------------------------------------------
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema='public' AND table_name='student_attendances'
           AND column_name='recorded_by'
    ) AND NOT EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema='public' AND table_name='student_attendances'
           AND column_name='created_by'
    ) THEN
        ALTER TABLE student_attendances RENAME COLUMN recorded_by TO created_by;
    END IF;
END $$;

ALTER TABLE student_attendances ADD COLUMN IF NOT EXISTS updated_by bigint;

UPDATE student_attendances
   SET updated_by = created_by
 WHERE updated_by IS NULL;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema='public' AND table_name='student_attendances'
           AND column_name='updated_by' AND is_nullable='YES'
    ) THEN
        ALTER TABLE student_attendances ALTER COLUMN updated_by SET NOT NULL;
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='student_attendances'::regclass
           AND conname='fk_student_attendances_updated_by'
    ) THEN
        ALTER TABLE student_attendances ADD CONSTRAINT fk_student_attendances_updated_by
            FOREIGN KEY (updated_by) REFERENCES users (id) ON DELETE RESTRICT;
    END IF;
END $$;

DROP TRIGGER IF EXISTS trg_student_attendances_bump_version ON student_attendances;
ALTER TABLE student_attendances DROP COLUMN IF EXISTS version;

UPDATE student_attendances
   SET source = 'manual_guru'
 WHERE source = 'ceklis_guru';

ALTER TABLE student_attendances DROP CONSTRAINT IF EXISTS ck_student_attendances_source;
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='student_attendances'::regclass
           AND conname='ck_student_attendances_source'
    ) THEN
        ALTER TABLE student_attendances ADD CONSTRAINT ck_student_attendances_source
            CHECK (source IN ('manual_guru', 'fallback_wali_kelas',
                              'auto_from_leave_request', 'manual_edit'));
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS ix_student_attendances_schedule_source
    ON student_attendances (schedule_id, source);
CREATE INDEX IF NOT EXISTS ix_student_attendances_student_schedule
    ON student_attendances (student_id, schedule_id);

CREATE OR REPLACE FUNCTION fn_student_attendances_guard() RETURNS trigger AS $$
DECLARE
    v_type             varchar(10);
    v_class_id         bigint;
    v_academic_year_id bigint;
BEGIN
    SELECT s.type, s.class_id, c.academic_year_id
      INTO v_type, v_class_id, v_academic_year_id
      FROM schedules s
      JOIN classes c ON c.id = s.class_id
     WHERE s.id = NEW.schedule_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Jadwal % tidak ditemukan', NEW.schedule_id;
    END IF;

    IF v_type <> 'pelajaran' THEN
        RAISE EXCEPTION 'Absensi siswa hanya untuk jadwal pelajaran (schedule_id=%)',
            NEW.schedule_id;
    END IF;

    IF TG_OP = 'INSERT' THEN
        NEW.class_id := v_class_id;
        NEW.academic_year_id := v_academic_year_id;
    ELSIF NEW.schedule_id IS DISTINCT FROM OLD.schedule_id
       OR NEW.student_id IS DISTINCT FROM OLD.student_id
       OR NEW.class_id IS DISTINCT FROM OLD.class_id
       OR NEW.academic_year_id IS DISTINCT FROM OLD.academic_year_id THEN
        RAISE EXCEPTION 'Identitas dan snapshot absensi tidak boleh diubah';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ---------------------------------------------------------------------------
-- 2. leave_requests
-- ---------------------------------------------------------------------------
ALTER TABLE leave_requests ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE leave_requests DROP CONSTRAINT IF EXISTS uq_leave_requests_student_date;
DROP INDEX IF EXISTS uq_leave_requests_student_date;
CREATE UNIQUE INDEX IF NOT EXISTS uq_leave_requests_active
    ON leave_requests (student_id, date)
    WHERE status IN ('draft', 'disetujui');

ALTER TABLE leave_requests DROP CONSTRAINT IF EXISTS fk_leave_requests_reviewed_by;
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='leave_requests'::regclass
           AND conname='fk_leave_requests_reviewed_by'
    ) THEN
        ALTER TABLE leave_requests ADD CONSTRAINT fk_leave_requests_reviewed_by
            FOREIGN KEY (reviewed_by) REFERENCES users (id) ON DELETE RESTRICT;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS ix_leave_requests_student_date
    ON leave_requests (student_id, date);

-- ---------------------------------------------------------------------------
-- 3. permission_letters
-- ---------------------------------------------------------------------------
ALTER TABLE permission_letters ADD COLUMN IF NOT EXISTS class_id bigint;
ALTER TABLE permission_letters ADD COLUMN IF NOT EXISTS letter_date date;

UPDATE permission_letters p
   SET class_id = s.class_id
  FROM students s
 WHERE s.id = p.student_id
   AND p.class_id IS NULL;

UPDATE permission_letters
   SET letter_date = created_at::date
 WHERE letter_date IS NULL;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema='public' AND table_name='permission_letters'
           AND column_name='class_id' AND is_nullable='YES'
    ) AND NOT EXISTS (SELECT 1 FROM permission_letters WHERE class_id IS NULL) THEN
        ALTER TABLE permission_letters ALTER COLUMN class_id SET NOT NULL;
    END IF;

    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema='public' AND table_name='permission_letters'
           AND column_name='letter_date' AND is_nullable='YES'
    ) AND NOT EXISTS (SELECT 1 FROM permission_letters WHERE letter_date IS NULL) THEN
        ALTER TABLE permission_letters ALTER COLUMN letter_date SET NOT NULL;
    END IF;
END $$;

ALTER TABLE permission_letters ALTER COLUMN note TYPE text;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='permission_letters'::regclass
           AND conname='fk_permission_letters_class'
    ) THEN
        ALTER TABLE permission_letters ADD CONSTRAINT fk_permission_letters_class
            FOREIGN KEY (class_id) REFERENCES classes (id) ON DELETE RESTRICT;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS ix_permission_letters_class_date
    ON permission_letters (class_id, letter_date);
CREATE INDEX IF NOT EXISTS ix_permission_letters_uploader_date
    ON permission_letters (uploaded_by, letter_date);

-- ---------------------------------------------------------------------------
-- 4. alpha_warning_logs
-- ---------------------------------------------------------------------------
ALTER TABLE alpha_warning_logs DROP CONSTRAINT IF EXISTS ck_alpha_warning_logs_days;
ALTER TABLE alpha_warning_logs DROP COLUMN IF EXISTS alpha_days;

CREATE UNIQUE INDEX IF NOT EXISTS uq_alpha_warning_logs_threshold
    ON alpha_warning_logs (student_id, academic_year_id, threshold);

-- ---------------------------------------------------------------------------
-- 5. teacher_attendances
-- ---------------------------------------------------------------------------
ALTER TABLE teacher_attendances ADD COLUMN IF NOT EXISTS scheduled_teacher_id bigint;

UPDATE teacher_attendances ta
   SET scheduled_teacher_id = s.teacher_id
  FROM schedules s
 WHERE s.id = ta.schedule_id
   AND ta.scheduled_teacher_id IS NULL;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema='public' AND table_name='teacher_attendances'
           AND column_name='scheduled_teacher_id' AND is_nullable='YES'
    ) AND NOT EXISTS (SELECT 1 FROM teacher_attendances WHERE scheduled_teacher_id IS NULL) THEN
        ALTER TABLE teacher_attendances ALTER COLUMN scheduled_teacher_id SET NOT NULL;
    END IF;
END $$;

ALTER TABLE teacher_attendances ADD COLUMN IF NOT EXISTS is_self_confirmed boolean NOT NULL DEFAULT false;
ALTER TABLE teacher_attendances ADD COLUMN IF NOT EXISTS corrected_by_user_id bigint;
ALTER TABLE teacher_attendances ADD COLUMN IF NOT EXISTS correction_reason text;

UPDATE teacher_attendances
   SET confirmation_method = 'manual_correction'
 WHERE confirmation_method = 'koreksi_admin';

ALTER TABLE teacher_attendances DROP CONSTRAINT IF EXISTS ck_teacher_attendances_confirmed;
ALTER TABLE teacher_attendances DROP CONSTRAINT IF EXISTS ck_teacher_attendances_method;
ALTER TABLE teacher_attendances DROP CONSTRAINT IF EXISTS ck_teacher_attendances_generated_role;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='teacher_attendances'::regclass
           AND conname='ck_teacher_attendances_method'
    ) THEN
        ALTER TABLE teacher_attendances ADD CONSTRAINT ck_teacher_attendances_method
            CHECK (confirmation_method IS NULL
                   OR confirmation_method IN ('qr_scan', 'kode_cadangan',
                                              'manual_correction'));
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='teacher_attendances'::regclass
           AND conname='ck_teacher_attendances_confirmed'
    ) THEN
        ALTER TABLE teacher_attendances ADD CONSTRAINT ck_teacher_attendances_confirmed
            CHECK (
                (status = 'hadir'
                 AND confirmed_teacher_id = scheduled_teacher_id
                 AND confirmed_at IS NOT NULL
                 AND confirmation_method IS NOT NULL)
                OR
                (status = 'guru_pengganti'
                 AND confirmed_teacher_id IS NOT NULL
                 AND confirmed_teacher_id <> scheduled_teacher_id
                 AND confirmed_at IS NOT NULL
                 AND confirmation_method IS NOT NULL)
                OR
                (status = 'tidak_hadir'
                 AND confirmed_teacher_id IS NULL
                 AND confirmed_at IS NULL
                 AND confirmation_method IS NULL)
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='teacher_attendances'::regclass
           AND conname='ck_teacher_attendances_correction_reason'
    ) THEN
        ALTER TABLE teacher_attendances ADD CONSTRAINT ck_teacher_attendances_correction_reason
            CHECK (confirmation_method IS DISTINCT FROM 'manual_correction'
                   OR (correction_reason IS NOT NULL
                       AND btrim(correction_reason) <> ''));
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='teacher_attendances'::regclass
           AND conname='fk_teacher_attendances_scheduled'
    ) THEN
        ALTER TABLE teacher_attendances ADD CONSTRAINT fk_teacher_attendances_scheduled
            FOREIGN KEY (scheduled_teacher_id) REFERENCES teachers (id) ON DELETE RESTRICT;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='teacher_attendances'::regclass
           AND conname='fk_teacher_attendances_corrected_by'
    ) THEN
        ALTER TABLE teacher_attendances ADD CONSTRAINT fk_teacher_attendances_corrected_by
            FOREIGN KEY (corrected_by_user_id) REFERENCES users (id) ON DELETE RESTRICT;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS ix_teacher_attendances_scheduled
    ON teacher_attendances (scheduled_teacher_id);
CREATE INDEX IF NOT EXISTS ix_teacher_attendances_corrected_by
    ON teacher_attendances (corrected_by_user_id);
CREATE INDEX IF NOT EXISTS ix_teacher_attendances_self_confirmed
    ON teacher_attendances (is_self_confirmed) WHERE is_self_confirmed = true;

CREATE OR REPLACE FUNCTION fn_teacher_attendances_guard() RETURNS trigger AS $$
DECLARE
    v_teacher_id bigint;
    v_type       varchar(10);
BEGIN
    IF TG_OP = 'UPDATE' AND NEW.schedule_id IS DISTINCT FROM OLD.schedule_id THEN
        RAISE EXCEPTION 'schedule_id kehadiran guru tidak boleh diubah';
    END IF;

    SELECT teacher_id, type
      INTO v_teacher_id, v_type
      FROM schedules
     WHERE id = NEW.schedule_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Jadwal % tidak ditemukan', NEW.schedule_id;
    END IF;

    IF v_type <> 'pelajaran' THEN
        RAISE EXCEPTION 'Kehadiran guru hanya untuk jadwal pelajaran (schedule_id=%)',
            NEW.schedule_id;
    END IF;

    NEW.scheduled_teacher_id := v_teacher_id;

    IF NEW.status IN ('hadir', 'guru_pengganti') THEN
        IF NEW.confirmed_teacher_id IS NULL THEN
            RAISE EXCEPTION 'confirmed_teacher_id wajib untuk status %', NEW.status;
        END IF;

        IF NEW.confirmed_teacher_id = v_teacher_id THEN
            NEW.status := 'hadir';
        ELSE
            NEW.status := 'guru_pengganti';
        END IF;
    ELSIF NEW.status = 'tidak_hadir' THEN
        NEW.confirmed_teacher_id := NULL;
        NEW.confirmation_method := NULL;
        NEW.confirmed_at := NULL;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ---------------------------------------------------------------------------
-- 6. teaching_journals
-- ---------------------------------------------------------------------------
ALTER TABLE teaching_journals ADD COLUMN IF NOT EXISTS filled_by_teacher_id bigint;
ALTER TABLE teaching_journals ADD COLUMN IF NOT EXISTS corrected_by_user_id bigint;
ALTER TABLE teaching_journals ADD COLUMN IF NOT EXISTS corrected_at timestamptz;
ALTER TABLE teaching_journals ADD COLUMN IF NOT EXISTS correction_reason text;
ALTER TABLE teaching_journals ALTER COLUMN materi TYPE text;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='teaching_journals'::regclass
           AND conname='fk_teaching_journals_filled_by'
    ) THEN
        ALTER TABLE teaching_journals ADD CONSTRAINT fk_teaching_journals_filled_by
            FOREIGN KEY (filled_by_teacher_id) REFERENCES teachers (id) ON DELETE RESTRICT;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='teaching_journals'::regclass
           AND conname='fk_teaching_journals_corrected_by'
    ) THEN
        ALTER TABLE teaching_journals ADD CONSTRAINT fk_teaching_journals_corrected_by
            FOREIGN KEY (corrected_by_user_id) REFERENCES users (id) ON DELETE RESTRICT;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS ix_teaching_journals_filled_by
    ON teaching_journals (filled_by_teacher_id);
CREATE INDEX IF NOT EXISTS ix_teaching_journals_corrected_by
    ON teaching_journals (corrected_by_user_id);

-- ---------------------------------------------------------------------------
-- 7. journal_reminder_logs
-- ---------------------------------------------------------------------------
ALTER TABLE journal_reminder_logs ADD COLUMN IF NOT EXISTS target_teacher_id bigint;

UPDATE journal_reminder_logs j
   SET target_teacher_id = s.teacher_id
  FROM schedules s
 WHERE s.id = j.schedule_id
   AND j.target_teacher_id IS NULL;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema='public' AND table_name='journal_reminder_logs'
           AND column_name='target_teacher_id' AND is_nullable='YES'
    ) AND NOT EXISTS (SELECT 1 FROM journal_reminder_logs WHERE target_teacher_id IS NULL) THEN
        ALTER TABLE journal_reminder_logs ALTER COLUMN target_teacher_id SET NOT NULL;
    END IF;
END $$;

ALTER TABLE journal_reminder_logs DROP CONSTRAINT IF EXISTS fk_journal_reminder_logs_schedule;
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='journal_reminder_logs'::regclass
           AND conname='fk_journal_reminder_logs_schedule'
    ) THEN
        ALTER TABLE journal_reminder_logs ADD CONSTRAINT fk_journal_reminder_logs_schedule
            FOREIGN KEY (schedule_id) REFERENCES schedules (id) ON DELETE RESTRICT;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='journal_reminder_logs'::regclass
           AND conname='fk_journal_reminder_logs_target'
    ) THEN
        ALTER TABLE journal_reminder_logs ADD CONSTRAINT fk_journal_reminder_logs_target
            FOREIGN KEY (target_teacher_id) REFERENCES teachers (id) ON DELETE RESTRICT;
    END IF;
END $$;

COMMENT ON COLUMN student_attendances.created_by IS
    'Pembuat pertama baris absensi; immutable saat edit.';
COMMENT ON COLUMN student_attendances.updated_by IS
    'Penulis terakhir baris absensi.';
COMMENT ON COLUMN permission_letters.letter_date IS
    'Tanggal berlakunya surat pulang/dispensasi.';
COMMENT ON COLUMN teacher_attendances.scheduled_teacher_id IS
    'Snapshot guru terjadwal dari schedules.teacher_id.';
COMMENT ON COLUMN teacher_attendances.is_self_confirmed IS
    'Audit: true bila generator QR adalah guru yang sama (multi-role).';
COMMENT ON COLUMN teaching_journals.filled_by_teacher_id IS
    'Guru pengisi jurnal; NULL hanya untuk admin-fill.';
COMMENT ON COLUMN journal_reminder_logs.target_teacher_id IS
    'Guru penerima pengingat (pengganti terkonfirmasi atau guru terjadwal).';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT column_name FROM information_schema.columns
--    WHERE table_name='student_attendances' ORDER BY ordinal_position;
--   SELECT conname FROM pg_constraint
--    WHERE conrelid='teacher_attendances'::regclass ORDER BY conname;
-- =============================================================================
