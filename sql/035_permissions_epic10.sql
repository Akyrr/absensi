-- =============================================================================
-- E-Absensi - 035: Permission Epic 10
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\035_permissions_epic10.sql
--
-- Isi perubahan:
--   1. Permission academic_year.migrate.
--   2. Grant hanya ke waka_kurikulum (F10.1).
--
-- Catatan:
--   - PRD Epic 10 tidak mencantumkan permission baru; kode ini ditambahkan
--     agar kewenangan F10.1 bisa ditegakkan terpisah dari academic_year.update
--     (Admin memegang update, tetapi tidak boleh menjalankan migrasi).
--   - F10.4 memakai academic_year.view yang sudah ada (admin + waka_kurikulum).
--   - Total setelah migrasi: 57 permission, 117 role_permissions (DB bersih).
--
-- Idempotent: ON CONFLICT untuk permissions dan role_permissions.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

INSERT INTO permissions (code, module, description) VALUES
    ('academic_year.migrate', 'academic_year',
     'Menjalankan Next Semester / Naik Kelas dan pembukaan tahun ajaran baru')
ON CONFLICT (code)
DO UPDATE SET module      = EXCLUDED.module,
              description = EXCLUDED.description;

INSERT INTO role_permissions (role_id, permission_id)
SELECT r.id, p.id
  FROM (VALUES ('academic_year.migrate', 'waka_kurikulum')) AS g(code, role_name)
  JOIN roles r       ON r.name = g.role_name
  JOIN permissions p ON p.code = g.code
ON CONFLICT DO NOTHING;

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT count(*) FROM permissions;                          -- 57
--   SELECT count(*) FROM role_permissions;                     -- 117
--   SELECT r.name FROM role_permissions rp
--     JOIN permissions p ON p.id = rp.permission_id
--     JOIN roles r ON r.id = rp.role_id
--    WHERE p.code = 'academic_year.migrate';
-- =============================================================================
