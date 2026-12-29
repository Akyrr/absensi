-- =============================================================================
-- E-Absensi - 051: Tabel dispensations (Epic 5 - fitur dispensasi)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\051_dispensations.sql
--
-- Isi perubahan:
--   1. Tabel dispensations: pengajuan dispensasi satu hari per siswa,
--      dialurkan seperti izin/sakit (draft -> disetujui/ditolak oleh wali kelas).
--   2. Source absensi baru 'auto_from_dispensation' pada student_attendances
--      dan activity_attendances (untuk hasil approve/reject dispensasi).
--   3. Tipe notifikasi baru DISPENSATION_APPROVED dan DISPENSATION_REJECTED.
--   4. Permission baru: dispensation.submit, dispensation.review,
--      dispensation.view + grant ke role terkait.
--
-- Catatan:
--   - Tabel ini TERPISAH dari permission_letters (surat pulang/dispensasi
--     tetap append-only sebagai dokumentasi, tanpa alur approve/reject).
--   - Idempotent: CREATE IF NOT EXISTS, DROP/ADD constraint, ON CONFLICT.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Tabel dispensations
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dispensations (
    id                bigint       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    student_id        bigint       NOT NULL,
    class_id          bigint       NOT NULL,
    date              date         NOT NULL,
    reason            varchar(500) NOT NULL,
    evidence_file_url varchar(1000) NOT NULL,
    status            varchar(12)  NOT NULL DEFAULT 'draft',
    reviewed_by       bigint,
    reviewed_at       timestamptz,
    created_at        timestamptz  NOT NULL DEFAULT now(),
    updated_at        timestamptz  NOT NULL DEFAULT now(),

    CONSTRAINT ck_dispensations_status
        CHECK (status IN ('draft', 'disetujui', 'ditolak')),
    CONSTRAINT ck_dispensations_reason
        CHECK (btrim(reason) <> ''),
    CONSTRAINT ck_dispensations_evidence
        CHECK (btrim(evidence_file_url) <> ''),
    CONSTRAINT ck_dispensations_review_state
        CHECK (
            (status = 'draft'
             AND reviewed_by IS NULL
             AND reviewed_at IS NULL)
            OR
            (status IN ('disetujui', 'ditolak')
             AND reviewed_at IS NOT NULL)
        ),
    CONSTRAINT fk_dispensations_student FOREIGN KEY (student_id)
        REFERENCES students (id) ON DELETE RESTRICT,
    CONSTRAINT fk_dispensations_class FOREIGN KEY (class_id)
        REFERENCES classes (id) ON DELETE RESTRICT,
    CONSTRAINT fk_dispensations_reviewed_by FOREIGN KEY (reviewed_by)
        REFERENCES users (id) ON DELETE RESTRICT
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_dispensations_active
    ON dispensations (student_id, date)
    WHERE status IN ('draft', 'disetujui');

CREATE INDEX IF NOT EXISTS ix_dispensations_status_date
    ON dispensations (status, date);
CREATE INDEX IF NOT EXISTS ix_dispensations_class_date
    ON dispensations (class_id, date);
CREATE INDEX IF NOT EXISTS ix_dispensations_student_date
    ON dispensations (student_id, date);

COMMENT ON TABLE  dispensations IS
    'Pengajuan dispensasi siswa satu hari (Epic 5). Satu baris aktif per siswa per tanggal.';
COMMENT ON COLUMN dispensations.student_id IS 'Siswa pengaju. FK RESTRICT.';
COMMENT ON COLUMN dispensations.class_id IS 'Snapshot kelas saat pengajuan; dipakai menulis absensi. FK RESTRICT.';
COMMENT ON COLUMN dispensations.date IS 'Tanggal dispensasi; unik aktif bersama student_id.';
COMMENT ON COLUMN dispensations.reason IS 'Keterangan dispensasi; wajib tidak kosong.';
COMMENT ON COLUMN dispensations.evidence_file_url IS 'URL file bukti; wajib. Validasi tipe/ukuran di Backend.';
COMMENT ON COLUMN dispensations.status IS 'draft (menunggu respons), disetujui, atau ditolak.';
COMMENT ON COLUMN dispensations.reviewed_by IS 'Wali Kelas yang merespons; FK RESTRICT.';
COMMENT ON COLUMN dispensations.reviewed_at IS 'Waktu respons; wajib terisi untuk status final.';

-- ---------------------------------------------------------------------------
-- 2. Source absensi baru 'auto_from_dispensation'
-- ---------------------------------------------------------------------------
ALTER TABLE student_attendances DROP CONSTRAINT IF EXISTS ck_student_attendances_source;
ALTER TABLE student_attendances ADD CONSTRAINT ck_student_attendances_source
    CHECK (source IN ('manual_guru', 'fallback_wali_kelas',
                      'auto_from_leave_request', 'auto_from_dispensation',
                      'manual_edit'));

ALTER TABLE activity_attendances DROP CONSTRAINT IF EXISTS ck_activity_attendances_source;
ALTER TABLE activity_attendances ADD CONSTRAINT ck_activity_attendances_source
    CHECK (source IN ('manual_wali_kelas', 'auto_from_leave_request',
                      'auto_from_dispensation', 'manual_correction'));

-- ---------------------------------------------------------------------------
-- 3. Tipe notifikasi dispensasi
-- ---------------------------------------------------------------------------
ALTER TABLE notifications DROP CONSTRAINT IF EXISTS ck_notifications_type;
ALTER TABLE notifications ADD CONSTRAINT ck_notifications_type
    CHECK (type IN (
        'JOURNAL_REMINDER',
        'ALPHA_WARNING',
        'SCHEDULE_TO_ACTIVITY',
        'ACTIVITY_CANCELLED',
        'LEAVE_REQUEST_APPROVED',
        'LEAVE_REQUEST_REJECTED',
        'DISPENSATION_APPROVED',
        'DISPENSATION_REJECTED',
        'CLASS_INVITE',
        'SISWA_INTI_ASSIGNED',
        'SISWA_INTI_REVOKED',
        'EXPORT_COMPLETED',
        'EXPORT_FAILED'
    ));

-- ---------------------------------------------------------------------------
-- 4. Permission dispensasi + grant
-- ---------------------------------------------------------------------------
INSERT INTO permissions (code, module, description) VALUES
    ('dispensation.submit', 'dispensation', 'Mengajukan dispensasi untuk diri sendiri'),
    ('dispensation.review', 'dispensation', 'Menyetujui atau menolak pengajuan dispensasi'),
    ('dispensation.view',   'dispensation', 'Melihat daftar dan detail dispensasi')
ON CONFLICT (code)
DO UPDATE SET module      = EXCLUDED.module,
              description = EXCLUDED.description;

INSERT INTO role_permissions (role_id, permission_id)
SELECT r.id, p.id
  FROM (VALUES
        -- submit: siswa & siswa inti (mirror leave_request.submit)
        ('dispensation.submit', 'siswa'),
        ('dispensation.submit', 'siswa_inti'),
        -- review: wali kelas (mirror leave_request.review)
        ('dispensation.review', 'wali_kelas'),
        -- view: ketujuh role, pembatasan data diterapkan di service
        ('dispensation.view', 'admin'),
        ('dispensation.view', 'waka_kurikulum'),
        ('dispensation.view', 'waka_kesiswaan'),
        ('dispensation.view', 'guru_mapel'),
        ('dispensation.view', 'wali_kelas'),
        ('dispensation.view', 'siswa_inti'),
        ('dispensation.view', 'siswa')
       ) AS m(code, role_name)
  JOIN permissions p ON p.code = m.code
  JOIN roles r ON r.name = m.role_name
ON CONFLICT (role_id, permission_id) DO NOTHING;

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT count(*) FROM permissions;        -- 80
--   SELECT count(*) FROM role_permissions;   -- 195
--   SELECT code, module FROM permissions WHERE code LIKE 'dispensation%';
--   SELECT column_name FROM information_schema.columns
--    WHERE table_name='dispensations' ORDER BY ordinal_position;
--   SELECT conname FROM pg_constraint
--    WHERE conrelid='dispensations'::regclass ORDER BY conname;
-- =============================================================================
