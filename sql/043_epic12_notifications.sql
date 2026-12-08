-- =============================================================================
-- E-Absensi - 043: Tabel notifications (Epic 12)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\043_epic12_notifications.sql
--
-- Isi perubahan:
--   1. Tabel notifications dengan PK UUID.
--   2. 11 tipe notifikasi kanonik Revisi 6.
--   3. idempotency_key UNIQUE NOT NULL (anti duplikasi retry event).
--   4. user_id ON DELETE CASCADE (data turunan internal akun).
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE IF NOT EXISTS notifications (
    id              uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         bigint      NOT NULL,
    type            varchar(40) NOT NULL,
    title           varchar(200) NOT NULL,
    message         text        NOT NULL,
    link_url        varchar(500),
    metadata        jsonb,
    idempotency_key varchar(200) NOT NULL,
    is_read         boolean     NOT NULL DEFAULT false,
    read_at         timestamptz,
    created_at      timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT ck_notifications_type CHECK (type IN (
        'JOURNAL_REMINDER',
        'ALPHA_WARNING',
        'SCHEDULE_TO_ACTIVITY',
        'ACTIVITY_CANCELLED',
        'LEAVE_REQUEST_APPROVED',
        'LEAVE_REQUEST_REJECTED',
        'CLASS_INVITE',
        'SISWA_INTI_ASSIGNED',
        'SISWA_INTI_REVOKED',
        'EXPORT_COMPLETED',
        'EXPORT_FAILED'
    )),
    CONSTRAINT ck_notifications_read CHECK (
        (is_read = false AND read_at IS NULL)
        OR (is_read = true AND read_at IS NOT NULL)
    ),
    CONSTRAINT uq_notifications_idempotency_key UNIQUE (idempotency_key),
    CONSTRAINT fk_notifications_user FOREIGN KEY (user_id)
        REFERENCES users (id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS ix_notifications_user_read_created
    ON notifications (user_id, is_read, created_at DESC);
CREATE INDEX IF NOT EXISTS ix_notifications_created_at
    ON notifications (created_at DESC);

COMMENT ON TABLE notifications IS
    'Notifikasi in-app per penerima (Epic 12).';
COMMENT ON COLUMN notifications.idempotency_key IS
    'Kunci idempotensi level database untuk mencegah duplikasi akibat retry event.';
COMMENT ON COLUMN notifications.metadata IS
    'Konteks terstruktur per tipe (job_id, schedule_id, student_id, dan sebagainya).';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT column_name FROM information_schema.columns
--    WHERE table_name='notifications' ORDER BY ordinal_position;
-- =============================================================================
