-- =============================================================================
-- E-Absensi - 050: Permission letter.view_all (Epic 5)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\050_permission_letter_view_all.sql
--
-- Isi perubahan:
--   1. Tambah permission permission_letter.view_all.
--   2. Grant ke waka_kurikulum.
--
-- Catatan:
--   - Permintaan requirement baru: permission_letter.view (PRD Revisi 6) hanya
--     untuk cakupan terbatas; view_all untuk melihat surat lintas kelas.
--   - Idempotent: ON CONFLICT untuk permissions dan role_permissions.
--   - Grant lain (admin, waka_kesiswaan) sengaja tidak ditambahkan agar sesuai
--     permintaan. Tambah lewat migrasi berikutnya bila diperlukan.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

INSERT INTO permissions (code, module, description) VALUES
    ('permission_letter.view_all', 'permission_letter',
     'Melihat seluruh surat pulang atau dispensasi lintas kelas')
ON CONFLICT (code)
DO UPDATE SET module = EXCLUDED.module,
              description = EXCLUDED.description;

INSERT INTO role_permissions (role_id, permission_id)
SELECT r.id, p.id
  FROM (VALUES
        ('permission_letter.view_all', 'waka_kurikulum')
       ) AS m(code, role_name)
  JOIN permissions p ON p.code = m.code
  JOIN roles r ON r.name = m.role_name
ON CONFLICT (role_id, permission_id) DO NOTHING;

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT p.code, string_agg(r.name, ', ') FROM permissions p
--     JOIN role_permissions rp ON rp.permission_id = p.id
--     JOIN roles r ON r.id = rp.role_id
--    WHERE p.code LIKE 'permission_letter%'
--    GROUP BY p.code ORDER BY p.code;
-- =============================================================================
