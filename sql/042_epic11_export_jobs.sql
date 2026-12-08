-- =============================================================================
-- E-Absensi - 042: Tabel utilitas export_jobs (Epic 11)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\042_epic11_export_jobs.sql
--
-- Isi perubahan:
--   1. Tabel export_jobs untuk export asinkron lintas Epic 5/6/7/8/11.
--   2. requested_by_user_id ON DELETE SET NULL (metadata job).
--   3. Index riwayat per pengguna dan pembersihan file kedaluwarsa.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE IF NOT EXISTS export_jobs (
    id                   bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    requested_by_user_id bigint,
    scope                varchar(40) NOT NULL,
    platform_scope       varchar(10) NOT NULL,
    filters              jsonb       NOT NULL DEFAULT '{}'::jsonb,
    status               varchar(12) NOT NULL DEFAULT 'pending',
    file_url             varchar(500),
    error_message        text,
    expires_at           timestamptz,
    created_at           timestamptz NOT NULL DEFAULT now(),
    completed_at         timestamptz,

    CONSTRAINT ck_export_jobs_scope CHECK (scope IN (
        'dashboard_admin',
        'guru_self',
        'wali_kelas_self',
        'student_attendance',
        'teacher_attendance',
        'teaching_journal',
        'school_activity_attendance'
    )),
    CONSTRAINT ck_export_jobs_platform CHECK (platform_scope IN ('web_only', 'all')),
    CONSTRAINT ck_export_jobs_status CHECK (status IN ('pending', 'processing', 'completed', 'failed')),
    CONSTRAINT ck_export_jobs_completed CHECK (
        (status = 'completed' AND file_url IS NOT NULL)
        OR status <> 'completed'
    ),
    CONSTRAINT ck_export_jobs_failed CHECK (
        (status = 'failed' AND error_message IS NOT NULL)
        OR status <> 'failed'
    ),
    CONSTRAINT fk_export_jobs_requested_by FOREIGN KEY (requested_by_user_id)
        REFERENCES users (id) ON DELETE SET NULL
);

CREATE INDEX IF NOT EXISTS ix_export_jobs_user_created
    ON export_jobs (requested_by_user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS ix_export_jobs_status_expires
    ON export_jobs (status, expires_at);

COMMENT ON TABLE export_jobs IS
    'Job export asinkron bersama Epic 5/6/7/8/11 (Epic 11).';
COMMENT ON COLUMN export_jobs.scope IS
    'Domain export: dashboard_admin, guru_self, wali_kelas_self, atau domain absensi/jurnal.';
COMMENT ON COLUMN export_jobs.platform_scope IS
    'web_only untuk lintas sekolah Admin/Waka; all untuk Guru/Wali Kelas.';
COMMENT ON COLUMN export_jobs.filters IS
    'Snapshot filter saat export diminta.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT column_name FROM information_schema.columns
--    WHERE table_name='export_jobs' ORDER BY ordinal_position;
-- =============================================================================
