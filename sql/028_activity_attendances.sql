-- =============================================================================
-- E-Absensi - 028: Tabel activity_attendances (Epic 8)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\028_activity_attendances.sql
--
-- Isi perubahan:
--   1. Tabel activity_attendances: absensi siswa pada jadwal kegiatan.
--   2. UNIQUE(schedule_id, student_id).
--   3. Trigger: hanya jadwal bertipe kegiatan.
--   4. Trigger updated_at memakai fn_set_updated_at dari 001.
--
-- Catatan:
--   - Tipe jadwal divalidasi di aplikasi (PRD F8.1); trigger di DB hanya
--     jaring pengaman agar baris kegiatan tidak bocor ke jadwal pelajaran.
--   - TIDAK ada kolom snapshot kelas/tahun ajaran: rekap memakai
--     schedules.class_id (sesuai PRD). Konsekuensi: edit kelas pada schedules
--     ikut mengubah rekap historis - Backend menolak edit bila sudah ada
--     absensi terkait.
--   - TIDAK ada kolom version: koreksi memakai updated_at (PRD F8.4).
--   - recorded_by_user_id SET NULL sesuai PRD; baris auto-sinkron F8.3 NULL.
--   - Status dan sumber memakai lowercase, konsisten dengan Epic 5.
--   - leave_requests (Epic 5) TIDAK punya FK ke sini; hubungan lewat event.
--   - Alpha harian (Epic 5) TIDAK membaca tabel ini.
--
-- Idempotent: CREATE TABLE/INDEX IF NOT EXISTS, CREATE OR REPLACE FUNCTION,
-- DROP TRIGGER IF EXISTS.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE IF NOT EXISTS activity_attendances (
    id                    bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    schedule_id           bigint      NOT NULL,
    student_id            bigint      NOT NULL,
    status                varchar(12) NOT NULL,
    note                  text,
    source                varchar(24) NOT NULL,
    recorded_by_user_id   bigint,
    updated_at            timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT uq_activity_attendances_schedule_student
        UNIQUE (schedule_id, student_id),
    CONSTRAINT ck_activity_attendances_status
        CHECK (status IN ('hadir', 'izin', 'sakit', 'alpha', 'dispensasi')),
    CONSTRAINT ck_activity_attendances_source
        CHECK (source IN ('manual_wali_kelas', 'auto_from_leave_request',
                          'manual_correction')),
    CONSTRAINT fk_activity_attendances_schedule FOREIGN KEY (schedule_id)
        REFERENCES schedules (id) ON DELETE RESTRICT,
    CONSTRAINT fk_activity_attendances_student FOREIGN KEY (student_id)
        REFERENCES students (id) ON DELETE RESTRICT,
    CONSTRAINT fk_activity_attendances_recorded_by FOREIGN KEY (recorded_by_user_id)
        REFERENCES users (id) ON DELETE SET NULL
);

-- schedule_id sudah jadi prefix unique; index khusus untuk riwayat per siswa.
CREATE INDEX IF NOT EXISTS ix_activity_attendances_student
    ON activity_attendances (student_id);
CREATE INDEX IF NOT EXISTS ix_activity_attendances_source
    ON activity_attendances (source);

DROP TRIGGER IF EXISTS trg_activity_attendances_updated_at ON activity_attendances;
CREATE TRIGGER trg_activity_attendances_updated_at
    BEFORE UPDATE ON activity_attendances
    FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at();

-- Absensi kegiatan hanya sah pada jadwal bertipe kegiatan.
CREATE OR REPLACE FUNCTION fn_activity_attendances_guard() RETURNS trigger AS $$
DECLARE
    v_type varchar(10);
BEGIN
    SELECT schedule_type
      INTO v_type
      FROM schedules
     WHERE id = NEW.schedule_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Jadwal % tidak ditemukan', NEW.schedule_id;
    END IF;

    IF v_type <> 'kegiatan' THEN
        RAISE EXCEPTION 'Absensi kegiatan hanya untuk jadwal kegiatan (schedule_id=%)',
            NEW.schedule_id;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_activity_attendances_guard ON activity_attendances;
CREATE TRIGGER trg_activity_attendances_guard
    BEFORE INSERT OR UPDATE ON activity_attendances
    FOR EACH ROW EXECUTE FUNCTION fn_activity_attendances_guard();

COMMENT ON TABLE  activity_attendances IS 'Absensi siswa pada jadwal kegiatan (Epic 8). Hanya schedule_type = kegiatan.';
COMMENT ON COLUMN activity_attendances.schedule_id IS 'Jadwal kegiatan; FK RESTRICT. Unique bersama student_id.';
COMMENT ON COLUMN activity_attendances.student_id IS 'Siswa peserta; FK RESTRICT.';
COMMENT ON COLUMN activity_attendances.status IS 'hadir, izin, sakit, alpha, atau dispensasi (sama dengan Epic 5).';
COMMENT ON COLUMN activity_attendances.note IS 'Catatan opsional.';
COMMENT ON COLUMN activity_attendances.source IS 'manual_wali_kelas, auto_from_leave_request, atau manual_correction.';
COMMENT ON COLUMN activity_attendances.recorded_by_user_id IS 'Pelaku terakhir; NULL untuk auto-sinkron. SET NULL bila akun dihapus.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT count(*) FROM activity_attendances;              -- 0
--   SELECT conname, contype FROM pg_constraint
--    WHERE conrelid = 'activity_attendances'::regclass ORDER BY conname;
--   SELECT indexname FROM pg_indexes WHERE tablename = 'activity_attendances';
-- =============================================================================
