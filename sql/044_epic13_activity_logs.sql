-- =============================================================================
-- E-Absensi - 044: Activity log kanonik Epic 13 (Revisi 6)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\044_epic13_activity_logs.sql
--
-- Isi perubahan:
--   1. event_code, epic_source, is_system_actor, snapshot nama/role pelaku.
--   2. target_description, payload, idempotency_key UNIQUE.
--   3. actor_user_id ON DELETE SET NULL; hapus target_* dan action/snapshot lama.
--
-- Catatan:
--   - Tanpa FK ke target (target hanya deskripsi/payload) agar log tetap utuh.
--   - epic_source memakai 11 kategori kanonik Epic 2-12.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

ALTER TABLE activity_logs ADD COLUMN IF NOT EXISTS event_code varchar(80);
ALTER TABLE activity_logs ADD COLUMN IF NOT EXISTS epic_source varchar(40);
ALTER TABLE activity_logs ADD COLUMN IF NOT EXISTS is_system_actor boolean NOT NULL DEFAULT false;
ALTER TABLE activity_logs ADD COLUMN IF NOT EXISTS actor_name_snapshot varchar(150);
ALTER TABLE activity_logs ADD COLUMN IF NOT EXISTS actor_role_snapshot varchar(150);
ALTER TABLE activity_logs ADD COLUMN IF NOT EXISTS target_description varchar(255);
ALTER TABLE activity_logs ADD COLUMN IF NOT EXISTS payload jsonb;
ALTER TABLE activity_logs ADD COLUMN IF NOT EXISTS idempotency_key varchar(200);

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
         WHERE table_schema='public' AND table_name='activity_logs'
           AND column_name='action'
    ) THEN
        UPDATE activity_logs SET event_code = action WHERE event_code IS NULL;
    END IF;
END $$;

UPDATE activity_logs SET event_code = 'UNKNOWN_EVENT' WHERE event_code IS NULL;
UPDATE activity_logs SET epic_source = 'data_master' WHERE epic_source IS NULL;
UPDATE activity_logs SET actor_name_snapshot = 'Sistem' WHERE actor_name_snapshot IS NULL;
UPDATE activity_logs SET target_description = COALESCE(target_description, event_code, '-')
 WHERE target_description IS NULL;
UPDATE activity_logs SET idempotency_key = gen_random_uuid()::text
 WHERE idempotency_key IS NULL;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM activity_logs WHERE event_code IS NULL) THEN
        ALTER TABLE activity_logs ALTER COLUMN event_code SET NOT NULL;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM activity_logs WHERE epic_source IS NULL) THEN
        ALTER TABLE activity_logs ALTER COLUMN epic_source SET NOT NULL;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM activity_logs WHERE actor_name_snapshot IS NULL) THEN
        ALTER TABLE activity_logs ALTER COLUMN actor_name_snapshot SET NOT NULL;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM activity_logs WHERE target_description IS NULL) THEN
        ALTER TABLE activity_logs ALTER COLUMN target_description SET NOT NULL;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM activity_logs WHERE idempotency_key IS NULL) THEN
        ALTER TABLE activity_logs ALTER COLUMN idempotency_key SET NOT NULL;
    END IF;
END $$;

DROP INDEX IF EXISTS ix_activity_logs_action;
DROP INDEX IF EXISTS ix_activity_logs_target;
DROP INDEX IF EXISTS ix_activity_logs_target_entity;
DROP INDEX IF EXISTS ix_activity_logs_actor;

ALTER TABLE activity_logs DROP COLUMN IF EXISTS target_user_id;
ALTER TABLE activity_logs DROP COLUMN IF EXISTS target_type;
ALTER TABLE activity_logs DROP COLUMN IF EXISTS target_id;
ALTER TABLE activity_logs DROP COLUMN IF EXISTS action;
ALTER TABLE activity_logs DROP COLUMN IF EXISTS snapshot;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='activity_logs'::regclass
           AND conname='fk_activity_logs_actor'
    ) THEN
        ALTER TABLE activity_logs ADD CONSTRAINT fk_activity_logs_actor
            FOREIGN KEY (actor_user_id) REFERENCES users (id) ON DELETE SET NULL;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='activity_logs'::regclass
           AND conname='ck_activity_logs_epic_source'
    ) THEN
        ALTER TABLE activity_logs ADD CONSTRAINT ck_activity_logs_epic_source
            CHECK (epic_source IN (
                'akun_role',
                'data_master',
                'jadwal_kegiatan',
                'absensi_siswa',
                'kehadiran_guru',
                'jurnal_mengajar',
                'absensi_kegiatan',
                'kelas_wali_kelas',
                'migrasi_tahun_ajaran',
                'rekap_export',
                'notifikasi'
            ));
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid='activity_logs'::regclass
           AND conname='ck_activity_logs_system_actor'
    ) THEN
        ALTER TABLE activity_logs ADD CONSTRAINT ck_activity_logs_system_actor
            CHECK (
                is_system_actor = false
                OR (actor_user_id IS NULL
                    AND actor_name_snapshot = 'Sistem'
                    AND actor_role_snapshot IS NULL)
            );
    END IF;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS uq_activity_logs_idempotency_key
    ON activity_logs (idempotency_key);
CREATE INDEX IF NOT EXISTS ix_activity_logs_actor_created
    ON activity_logs (actor_user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS ix_activity_logs_event_created
    ON activity_logs (event_code, created_at DESC);
CREATE INDEX IF NOT EXISTS ix_activity_logs_epic_created
    ON activity_logs (epic_source, created_at DESC);
CREATE INDEX IF NOT EXISTS ix_activity_logs_created_at
    ON activity_logs (created_at DESC);

COMMENT ON TABLE activity_logs IS
    'Audit trail append-only lintas Epic 2-12 (Epic 13).';
COMMENT ON COLUMN activity_logs.epic_source IS
    'Kategori asal event: akun_role, data_master, jadwal_kegiatan, absensi_siswa, kehadiran_guru, jurnal_mengajar, absensi_kegiatan, kelas_wali_kelas, migrasi_tahun_ajaran, rekap_export, notifikasi.';
COMMENT ON COLUMN activity_logs.idempotency_key IS
    'Kunci idempotensi deterministik; mencegah baris log ganda saat event retry.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT column_name FROM information_schema.columns
--    WHERE table_name='activity_logs' ORDER BY ordinal_position;
-- =============================================================================
