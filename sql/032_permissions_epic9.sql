-- =============================================================================
-- E-Absensi - 032: Permission Epic 9
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\032_permissions_epic9.sql
--
-- Isi perubahan:
--   1. 5 permission Epic 9 (homeroom, class_member).
--   2. 7 grant sesuai matriks PRD Epic 9.
--
-- Catatan:
--   - F9.2 (monitoring) hanya Admin; Waka Kurikulum tidak diberi.
--   - Cakupan data (kelas tanggung jawab Wali Kelas, kelas sendiri untuk
--     Siswa/Siswa Inti) divalidasi Backend.
--   - Total setelah migrasi: 56 permission, 116 role_permissions (DB bersih).
--
-- Idempotent: ON CONFLICT untuk permissions dan role_permissions.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

INSERT INTO permissions (code, module, description) VALUES
    ('homeroom.assign',        'homeroom',     'Menentukan atau mengubah Wali Kelas'),
    ('homeroom.view',          'homeroom',     'Melihat daftar Wali Kelas dan monitoring kelas'),
    ('class_member.invite',    'class_member', 'Mengundang siswa ke kelas'),
    ('class_member.manage_core','class_member','Menetapkan atau mengubah Siswa Inti'),
    ('class_member.view',      'class_member', 'Melihat anggota kelas dan Siswa Inti')
ON CONFLICT (code)
DO UPDATE SET module      = EXCLUDED.module,
              description = EXCLUDED.description;

INSERT INTO role_permissions (role_id, permission_id)
SELECT r.id, p.id
  FROM (VALUES
        ('homeroom.assign',         'admin'),
        ('homeroom.view',           'admin'),
        ('class_member.invite',     'wali_kelas'),
        ('class_member.manage_core','wali_kelas'),
        ('class_member.view',       'wali_kelas'),
        ('class_member.view',       'siswa_inti'),
        ('class_member.view',       'siswa')
       ) AS g(code, role_name)
  JOIN roles r       ON r.name = g.role_name
  JOIN permissions p ON p.code = g.code
ON CONFLICT DO NOTHING;

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT count(*) FROM permissions;                          -- 56
--   SELECT count(*) FROM role_permissions;                     -- 116
--   SELECT p.code, r.name FROM role_permissions rp
--     JOIN permissions p ON p.id = rp.permission_id
--     JOIN roles r ON r.id = rp.role_id
--    WHERE p.code IN ('homeroom.assign','homeroom.view',
--                     'class_member.invite','class_member.manage_core',
--                     'class_member.view')
--    ORDER BY p.code, r.name;
-- =============================================================================
