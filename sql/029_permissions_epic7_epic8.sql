-- =============================================================================
-- E-Absensi - 029: Permission Epic 7 dan Epic 8
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\029_permissions_epic7_epic8.sql
--
-- Isi perubahan:
--   1. 4 permission Epic 7 (journal).
--   2. 4 permission Epic 8 (activity_attendance).
--   3. 15 grant sesuai matriks PRD.
--   4. Komentar target activity_logs ditambah tipe Epic 7/8.
--
-- Catatan:
--   - Admin diberi journal.view_all (keputusan tim) agar bisa masuk halaman
--     koreksi F7.4; matriks PRD hanya menyebut Waka Kurikulum.
--   - Cakupan data (jurnal sendiri, kelas sendiri) divalidasi Backend.
--   - Total setelah migrasi: 51 permission, 109 role_permissions (DB bersih).
--
-- Idempotent: ON CONFLICT untuk permissions dan role_permissions.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

INSERT INTO permissions (code, module, description) VALUES
    -- Epic 7
    ('journal.fill',          'journal',           'Mengisi atau mengubah jurnal hari yang sama'),
    ('journal.view',          'journal',           'Melihat dan mengunduh jurnal sendiri'),
    ('journal.view_all',      'journal',           'Melihat dan merekap jurnal seluruh guru'),
    ('journal.manage',        'journal',           'Mengoreksi isi jurnal mana pun'),
    -- Epic 8
    ('activity_attendance.view_participants', 'activity_attendance', 'Melihat daftar peserta kegiatan'),
    ('activity_attendance.fill',              'activity_attendance', 'Mengisi atau mengubah absensi kegiatan'),
    ('activity_attendance.view_all',          'activity_attendance', 'Melihat dan merekap absensi kegiatan lintas sekolah'),
    ('activity_attendance.manage',            'activity_attendance', 'Mengoreksi absensi kegiatan mana pun')
ON CONFLICT (code)
DO UPDATE SET module      = EXCLUDED.module,
              description = EXCLUDED.description;

-- Matriks grant Epic 7 dan Epic 8.
INSERT INTO role_permissions (role_id, permission_id)
SELECT r.id, p.id
  FROM (VALUES
        -- Epic 7: jurnal
        ('journal.fill',                   'guru_mapel'),
        ('journal.view',                   'guru_mapel'),
        ('journal.view_all',               'waka_kurikulum'),
        ('journal.view_all',               'admin'),
        ('journal.manage',                 'admin'),
        -- Epic 8: absensi kegiatan
        ('activity_attendance.view_participants', 'wali_kelas'),
        ('activity_attendance.view_participants', 'admin'),
        ('activity_attendance.view_participants', 'waka_kurikulum'),
        ('activity_attendance.view_participants', 'waka_kesiswaan'),
        ('activity_attendance.fill',              'wali_kelas'),
        ('activity_attendance.view_all',          'admin'),
        ('activity_attendance.view_all',          'waka_kurikulum'),
        ('activity_attendance.view_all',          'waka_kesiswaan'),
        ('activity_attendance.manage',            'admin'),
        ('activity_attendance.manage',            'waka_kurikulum')
       ) AS g(code, role_name)
  JOIN roles r       ON r.name = g.role_name
  JOIN permissions p ON p.code = g.code
ON CONFLICT DO NOTHING;

COMMENT ON COLUMN activity_logs.target_type IS
    'Tipe target generik: USER, STUDENT, TEACHER, CLASS, SUBJECT, ACADEMIC_YEAR, SCHEDULE, TEACHER_ATTENDANCE, STUDENT_ATTENDANCE, LEAVE_REQUEST, PERMISSION_LETTER, ALPHA_WARNING, TEACHING_JOURNAL, JOURNAL_REMINDER, ACTIVITY_ATTENDANCE. Tanpa CHECK agar mudah bertambah.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT count(*) FROM permissions;                          -- 51
--   SELECT module, count(*) FROM permissions GROUP BY module ORDER BY module;
--   SELECT count(*) FROM role_permissions;                     -- 109
--   SELECT r.name, count(*) FROM role_permissions rp
--     JOIN roles r ON r.id = rp.role_id GROUP BY r.name ORDER BY r.name;
-- =============================================================================
