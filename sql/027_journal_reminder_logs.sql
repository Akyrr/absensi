-- =============================================================================
-- E-Absensi - 027: Tabel journal_reminder_logs (Epic 7 F7.5)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\027_journal_reminder_logs.sql
--
-- Isi perubahan:
--   1. Tabel journal_reminder_logs: satu baris per jadwal yang pengingatnya
--      sudah terpicu (UNIQUE schedule_id) -> job idempoten.
--   2. FK schedule_id ON DELETE CASCADE.
--   3. Index monitoring triggered_at + index schedules (schedule_date, end_time)
--      untuk job F7.5.
--
-- Catatan:
--   - Pengingat dipicu tepat 1 kali per jadwal setelah end_time terlewati dan
--     jurnal belum ada. UNIQUE(schedule_id) menolak retry ganda.
--   - CASCADE dipilih karena log ini bukan riwayat akademik: hapus jadwal yang
--     belum punya jurnal tidak boleh ditahan log pengingat. Jadwal yang sudah
--     punya jurnal tetap tertahan teaching_journals (RESTRICT).
--   - Tipe jadwal apa pun (pelajaran/kegiatan) masuk cakupan job.
--
-- Idempotent: CREATE TABLE/INDEX IF NOT EXISTS.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE IF NOT EXISTS journal_reminder_logs (
    id           bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    schedule_id  bigint      NOT NULL,
    triggered_at timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT uq_journal_reminder_logs_schedule UNIQUE (schedule_id),
    CONSTRAINT fk_journal_reminder_logs_schedule FOREIGN KEY (schedule_id)
        REFERENCES schedules (id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS ix_journal_reminder_logs_triggered_at
    ON journal_reminder_logs (triggered_at DESC);

-- Job F7.5 mencari jadwal yang end_time-nya sudah lewat, tanpa membatasi tipe.
CREATE INDEX IF NOT EXISTS ix_schedules_date_end
    ON schedules (schedule_date, end_time);

COMMENT ON TABLE  journal_reminder_logs IS 'Log pengingat jurnal belum diisi (Epic 7 F7.5). Satu baris per jadwal; job idempoten.';
COMMENT ON COLUMN journal_reminder_logs.schedule_id IS 'Jadwal yang pengingatnya terpicu; unik. CASCADE bila jadwal dihapus.';
COMMENT ON COLUMN journal_reminder_logs.triggered_at IS 'Waktu pengingat terpicu pertama kali.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT count(*) FROM journal_reminder_logs;             -- 0
--   SELECT indexname FROM pg_indexes
--    WHERE indexname IN ('ix_journal_reminder_logs_triggered_at',
--                        'ix_schedules_date_end');
-- =============================================================================
