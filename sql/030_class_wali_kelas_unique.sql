-- =============================================================================
-- E-Absensi - 030: Satu akun maksimal satu kelas sebagai Wali Kelas (Epic 9)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\030_class_wali_kelas_unique.sql
--
-- Isi perubahan:
--   1. UNIQUE(wali_kelas_user_id) pada classes.
--
-- Catatan:
--   - PostgreSQL menganggap NULL berbeda, jadi banyak kelas tanpa wali tetap
--     boleh (nullable unique).
--   - Constraint global (lintas tahun ajaran) sesuai PRD Epic 9. Akibatnya,
--     akun tidak bisa menjadi wali dua kelas sekaligus meski beda tahun;
--     penugasan lama harus dicabut lebih dulu.
--   - Role wali_kelas di user_roles TIDAK disinkronkan trigger; F9.1 menulis
--     classes + user_roles dalam satu transaksi di Backend.
--
-- Idempotent: DROP CONSTRAINT IF EXISTS + ADD CONSTRAINT.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

ALTER TABLE classes
    DROP CONSTRAINT IF EXISTS uq_classes_wali_kelas;

ALTER TABLE classes
    ADD CONSTRAINT uq_classes_wali_kelas UNIQUE (wali_kelas_user_id);

COMMENT ON CONSTRAINT uq_classes_wali_kelas ON classes IS
    'Satu akun hanya boleh menjadi Wali Kelas untuk satu kelas (Epic 9 F9.1). Banyak NULL diperbolehkan.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT conname, pg_get_constraintdef(oid) FROM pg_constraint
--    WHERE conname = 'uq_classes_wali_kelas';
-- =============================================================================
