-- =============================================================================
-- E-Absensi - 045: RBAC kanonik PRD Utama Revisi 6 (Epic 2-13)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\045_permissions_revision6.sql
--
-- Isi perubahan:
--   1. Menetapkan ulang 76 permission kanonik Revisi 6.
--   2. Menetapkan ulang matriks role_permissions (184 grant).
--   3. Menghapus permission lama yang tidak lagi ada di PRD:
--      activity_attendance.fill/manage, attendance.update,
--      class_member.manage_core, journal.manage, journal.view,
--      permission.view, schedule.convert_activity,
--      schedule.download_template, schedule.import.
--
-- Catatan:
--   - staff_summary.* di Epic 14 BUKAN permission; itu field response API.
--   - File ini idempotent: permission di-upsert, grant dibangun ulang.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

INSERT INTO permissions (code, module, description) VALUES
    -- Epic 2
    ('account.view',                        'account',             'Melihat daftar dan detail akun'),
    ('account.create',                      'account',             'Menambah akun staf'),
    ('account.update',                      'account',             'Mengubah data akun'),
    ('account.set_status',                  'account',             'Mengaktifkan atau menonaktifkan akun'),
    ('account.delete',                      'account',             'Menghapus akun staf tanpa riwayat'),
    ('role.assign',                         'role',                'Memberi atau mencabut role akun'),
    -- Epic 3
    ('student.view',                        'student',             'Melihat daftar dan detail siswa'),
    ('student.update',                      'student',             'Mengubah nama, NISN, dan kelas siswa'),
    ('teacher.view',                        'teacher',             'Melihat daftar dan detail guru'),
    ('teacher.create',                      'teacher',             'Menambah data guru'),
    ('teacher.update',                      'teacher',             'Mengubah data guru'),
    ('class.view',                          'class',               'Melihat daftar dan detail kelas'),
    ('class.create',                        'class',               'Menambah kelas'),
    ('class.update',                        'class',               'Mengubah atau menonaktifkan kelas'),
    ('class.delete',                        'class',               'Menghapus kelas'),
    ('subject.view',                        'subject',             'Melihat daftar mata pelajaran'),
    ('subject.create',                      'subject',             'Menambah mata pelajaran'),
    ('subject.update',                      'subject',             'Mengubah atau menonaktifkan mata pelajaran'),
    ('subject.delete',                      'subject',             'Menghapus mata pelajaran'),
    ('academic_year.view',                  'academic_year',       'Melihat daftar tahun ajaran'),
    ('academic_year.create',                'academic_year',       'Menambah tahun ajaran'),
    ('academic_year.update',                'academic_year',       'Mengubah metadata tahun ajaran'),
    ('academic_year.delete',                'academic_year',       'Menghapus tahun ajaran'),
    -- Epic 4
    ('schedule_template.view',              'schedule_template',   'Melihat pola jadwal mingguan'),
    ('schedule_template.import',            'schedule_template',   'Import pola jadwal mingguan dari Excel'),
    ('schedule_template.manage',            'schedule_template',   'Menambah, mengubah, menonaktifkan pola'),
    ('schedule.view',                       'schedule',            'Melihat jadwal harian sesuai cakupan'),
    ('schedule.update',                     'schedule',            'Mengubah jadwal harian insidental'),
    ('schedule.delete',                     'schedule',            'Menghapus jadwal harian'),
    ('school_holiday.view',                 'school_holiday',      'Melihat hari libur dan banner'),
    ('school_holiday.manage',               'school_holiday',      'Mengelola hari libur sekolah'),
    ('school_activity.view',                'school_activity',     'Melihat kegiatan sekolah'),
    ('school_activity.manage',              'school_activity',     'Mengelola kegiatan sekolah'),
    -- Epic 5
    ('attendance.input',                    'attendance',          'Mengisi ceklis absensi siswa'),
    ('attendance.input_fallback',           'attendance',          'Mengisi absensi fallback wali kelas'),
    ('attendance.edit',                     'attendance',          'Mengubah absensi yang sudah tercatat'),
    ('attendance.view',                     'attendance',          'Melihat dan memfilter absensi'),
    ('attendance.recap',                    'attendance',          'Melihat rekap agregat absensi'),
    ('attendance.export',                   'attendance',          'Mengekspor rekap absensi'),
    ('leave_request.submit',                'leave_request',       'Mengajukan izin atau sakit'),
    ('leave_request.view',                  'leave_request',       'Melihat pengajuan izin atau sakit'),
    ('leave_request.review',                'leave_request',       'Menyetujui atau menolak pengajuan'),
    ('leave_request.view_class_summary',    'leave_request',       'Melihat ringkasan izin sekelas'),
    ('permission_letter.upload',            'permission_letter',   'Mengunggah surat pulang atau dispensasi'),
    ('permission_letter.view',              'permission_letter',   'Melihat surat pulang atau dispensasi'),
    -- Epic 6
    ('teacher_attendance.generate_qr',      'teacher_attendance',  'Generate QR dan kode cadangan'),
    ('teacher_attendance.confirm',          'teacher_attendance',  'Konfirmasi kehadiran guru'),
    ('teacher_attendance.view',             'teacher_attendance',  'Melihat data kehadiran guru'),
    ('teacher_attendance.annotate',         'teacher_attendance',  'Menambah keterangan kehadiran guru'),
    ('teacher_attendance.correct',          'teacher_attendance',  'Mencatat atau mengoreksi kehadiran guru'),
    ('teacher_attendance.export',           'teacher_attendance',  'Mengekspor data kehadiran guru'),
    -- Epic 7
    ('journal.fill',                        'journal',             'Mengisi jurnal mengajar'),
    ('journal.view_own',                    'journal',             'Melihat jurnal milik sendiri'),
    ('journal.view_all',                    'journal',             'Melihat dan merekap jurnal semua guru'),
    ('journal.correct',                     'journal',             'Mengoreksi atau mengisi jurnal manual'),
    -- Epic 8
    ('activity_attendance.view_participants','activity_attendance', 'Melihat kegiatan dan peserta'),
    ('activity_attendance.input',           'activity_attendance', 'Mengisi absensi kegiatan kelasnya'),
    ('activity_attendance.view_class',      'activity_attendance', 'Melihat riwayat absensi kegiatan kelasnya'),
    ('activity_attendance.export_class',    'activity_attendance', 'Mengekspor absensi kegiatan kelasnya'),
    ('activity_attendance.view_all',        'activity_attendance', 'Melihat absensi kegiatan lintas sekolah'),
    ('activity_attendance.correct',         'activity_attendance', 'Mengoreksi absensi kegiatan'),
    -- Epic 9
    ('homeroom.assign',                     'homeroom',            'Menentukan atau mencabut wali kelas'),
    ('homeroom.view',                       'homeroom',            'Melihat daftar wali kelas'),
    ('class_member.invite',                 'class_member',        'Mengundang siswa ke kelas'),
    ('siswa_inti.assign',                   'siswa_inti',          'Menetapkan posisi Siswa Inti'),
    ('class_member.view',                   'class_member',        'Melihat anggota kelas dan Siswa Inti'),
    -- Epic 10
    ('academic_year.migrate',               'academic_year',       'Menjalankan migrasi tahun ajaran'),
    ('academic_year.view_migration_history','academic_year',       'Melihat riwayat migrasi tahun ajaran'),
    -- Epic 11
    ('report.view_all',                     'report',              'Melihat rekap terpadu 4 domain'),
    ('report.view_kesiswaan',               'report',              'Melihat rekap terpadu 2 domain kesiswaan'),
    ('report.export',                       'report',              'Mengekspor laporan dan riwayat export'),
    ('report.view_self',                    'report',              'Melihat rekap gabungan miliknya'),
    ('report.view_class',                   'report',              'Melihat rekap gabungan kelasnya'),
    -- Epic 12
    ('notification.view',                   'notification',        'Melihat notifikasi miliknya'),
    ('notification.mark_read',              'notification',        'Menandai notifikasi sebagai dibaca'),
    -- Epic 13
    ('activity_log.view',                   'activity_log',        'Melihat dan memfilter riwayat aktivitas')
ON CONFLICT (code)
DO UPDATE SET module = EXCLUDED.module,
              description = EXCLUDED.description;

-- Hapus permission yang sudah tidak ada di PRD Revisi 6.
DELETE FROM role_permissions;
DELETE FROM permissions;

INSERT INTO permissions (code, module, description) VALUES
    ('account.view',                        'account',             'Melihat daftar dan detail akun'),
    ('account.create',                      'account',             'Menambah akun staf'),
    ('account.update',                      'account',             'Mengubah data akun'),
    ('account.set_status',                  'account',             'Mengaktifkan atau menonaktifkan akun'),
    ('account.delete',                      'account',             'Menghapus akun staf tanpa riwayat'),
    ('role.assign',                         'role',                'Memberi atau mencabut role akun'),
    ('student.view',                        'student',             'Melihat daftar dan detail siswa'),
    ('student.update',                      'student',             'Mengubah nama, NISN, dan kelas siswa'),
    ('teacher.view',                        'teacher',             'Melihat daftar dan detail guru'),
    ('teacher.create',                      'teacher',             'Menambah data guru'),
    ('teacher.update',                      'teacher',             'Mengubah data guru'),
    ('class.view',                          'class',               'Melihat daftar dan detail kelas'),
    ('class.create',                        'class',               'Menambah kelas'),
    ('class.update',                        'class',               'Mengubah atau menonaktifkan kelas'),
    ('class.delete',                        'class',               'Menghapus kelas'),
    ('subject.view',                        'subject',             'Melihat daftar mata pelajaran'),
    ('subject.create',                      'subject',             'Menambah mata pelajaran'),
    ('subject.update',                      'subject',             'Mengubah atau menonaktifkan mata pelajaran'),
    ('subject.delete',                      'subject',             'Menghapus mata pelajaran'),
    ('academic_year.view',                  'academic_year',       'Melihat daftar tahun ajaran'),
    ('academic_year.create',                'academic_year',       'Menambah tahun ajaran'),
    ('academic_year.update',                'academic_year',       'Mengubah metadata tahun ajaran'),
    ('academic_year.delete',                'academic_year',       'Menghapus tahun ajaran'),
    ('schedule_template.view',              'schedule_template',   'Melihat pola jadwal mingguan'),
    ('schedule_template.import',            'schedule_template',   'Import pola jadwal mingguan dari Excel'),
    ('schedule_template.manage',            'schedule_template',   'Menambah, mengubah, menonaktifkan pola'),
    ('schedule.view',                       'schedule',            'Melihat jadwal harian sesuai cakupan'),
    ('schedule.update',                     'schedule',            'Mengubah jadwal harian insidental'),
    ('schedule.delete',                     'schedule',            'Menghapus jadwal harian'),
    ('school_holiday.view',                 'school_holiday',      'Melihat hari libur dan banner'),
    ('school_holiday.manage',               'school_holiday',      'Mengelola hari libur sekolah'),
    ('school_activity.view',                'school_activity',     'Melihat kegiatan sekolah'),
    ('school_activity.manage',              'school_activity',     'Mengelola kegiatan sekolah'),
    ('attendance.input',                    'attendance',          'Mengisi ceklis absensi siswa'),
    ('attendance.input_fallback',           'attendance',          'Mengisi absensi fallback wali kelas'),
    ('attendance.edit',                     'attendance',          'Mengubah absensi yang sudah tercatat'),
    ('attendance.view',                     'attendance',          'Melihat dan memfilter absensi'),
    ('attendance.recap',                    'attendance',          'Melihat rekap agregat absensi'),
    ('attendance.export',                   'attendance',          'Mengekspor rekap absensi'),
    ('leave_request.submit',                'leave_request',       'Mengajukan izin atau sakit'),
    ('leave_request.view',                  'leave_request',       'Melihat pengajuan izin atau sakit'),
    ('leave_request.review',                'leave_request',       'Menyetujui atau menolak pengajuan'),
    ('leave_request.view_class_summary',    'leave_request',       'Melihat ringkasan izin sekelas'),
    ('permission_letter.upload',            'permission_letter',   'Mengunggah surat pulang atau dispensasi'),
    ('permission_letter.view',              'permission_letter',   'Melihat surat pulang atau dispensasi'),
    ('teacher_attendance.generate_qr',      'teacher_attendance',  'Generate QR dan kode cadangan'),
    ('teacher_attendance.confirm',          'teacher_attendance',  'Konfirmasi kehadiran guru'),
    ('teacher_attendance.view',             'teacher_attendance',  'Melihat data kehadiran guru'),
    ('teacher_attendance.annotate',         'teacher_attendance',  'Menambah keterangan kehadiran guru'),
    ('teacher_attendance.correct',          'teacher_attendance',  'Mencatat atau mengoreksi kehadiran guru'),
    ('teacher_attendance.export',           'teacher_attendance',  'Mengekspor data kehadiran guru'),
    ('journal.fill',                        'journal',             'Mengisi jurnal mengajar'),
    ('journal.view_own',                    'journal',             'Melihat jurnal milik sendiri'),
    ('journal.view_all',                    'journal',             'Melihat dan merekap jurnal semua guru'),
    ('journal.correct',                     'journal',             'Mengoreksi atau mengisi jurnal manual'),
    ('activity_attendance.view_participants','activity_attendance', 'Melihat kegiatan dan peserta'),
    ('activity_attendance.input',           'activity_attendance', 'Mengisi absensi kegiatan kelasnya'),
    ('activity_attendance.view_class',      'activity_attendance', 'Melihat riwayat absensi kegiatan kelasnya'),
    ('activity_attendance.export_class',    'activity_attendance', 'Mengekspor absensi kegiatan kelasnya'),
    ('activity_attendance.view_all',        'activity_attendance', 'Melihat absensi kegiatan lintas sekolah'),
    ('activity_attendance.correct',         'activity_attendance', 'Mengoreksi absensi kegiatan'),
    ('homeroom.assign',                     'homeroom',            'Menentukan atau mencabut wali kelas'),
    ('homeroom.view',                       'homeroom',            'Melihat daftar wali kelas'),
    ('class_member.invite',                 'class_member',        'Mengundang siswa ke kelas'),
    ('siswa_inti.assign',                   'siswa_inti',          'Menetapkan posisi Siswa Inti'),
    ('class_member.view',                   'class_member',        'Melihat anggota kelas dan Siswa Inti'),
    ('academic_year.migrate',               'academic_year',       'Menjalankan migrasi tahun ajaran'),
    ('academic_year.view_migration_history','academic_year',       'Melihat riwayat migrasi tahun ajaran'),
    ('report.view_all',                     'report',              'Melihat rekap terpadu 4 domain'),
    ('report.view_kesiswaan',               'report',              'Melihat rekap terpadu 2 domain kesiswaan'),
    ('report.export',                       'report',              'Mengekspor laporan dan riwayat export'),
    ('report.view_self',                    'report',              'Melihat rekap gabungan miliknya'),
    ('report.view_class',                   'report',              'Melihat rekap gabungan kelasnya'),
    ('notification.view',                   'notification',        'Melihat notifikasi miliknya'),
    ('notification.mark_read',              'notification',        'Menandai notifikasi sebagai dibaca'),
    ('activity_log.view',                   'activity_log',        'Melihat dan memfilter riwayat aktivitas');

INSERT INTO role_permissions (role_id, permission_id)
SELECT r.id, p.id
  FROM (VALUES
        -- Epic 2
        ('account.view','admin'),('account.create','admin'),('account.update','admin'),
        ('account.set_status','admin'),('account.delete','admin'),('role.assign','admin'),
        -- Epic 3
        ('student.view','admin'),('student.view','waka_kurikulum'),
        ('student.view','waka_kesiswaan'),('student.view','wali_kelas'),
        ('student.update','admin'),('student.update','waka_kurikulum'),
        ('teacher.view','admin'),('teacher.view','waka_kurikulum'),
        ('teacher.create','admin'),('teacher.create','waka_kurikulum'),
        ('teacher.update','admin'),('teacher.update','waka_kurikulum'),
        ('class.view','admin'),('class.view','waka_kurikulum'),('class.view','waka_kesiswaan'),
        ('class.view','guru_mapel'),('class.view','wali_kelas'),('class.view','siswa_inti'),
        ('class.view','siswa'),
        ('class.create','admin'),('class.create','waka_kurikulum'),
        ('class.update','admin'),('class.update','waka_kurikulum'),
        ('class.delete','admin'),('class.delete','waka_kurikulum'),
        ('subject.view','admin'),('subject.view','waka_kurikulum'),('subject.view','guru_mapel'),
        ('subject.create','admin'),('subject.create','waka_kurikulum'),
        ('subject.update','admin'),('subject.update','waka_kurikulum'),
        ('subject.delete','admin'),('subject.delete','waka_kurikulum'),
        ('academic_year.view','admin'),('academic_year.view','waka_kurikulum'),
        ('academic_year.create','admin'),('academic_year.update','admin'),
        ('academic_year.delete','admin'),
        -- Epic 4
        ('schedule_template.view','admin'),('schedule_template.view','waka_kurikulum'),
        ('schedule_template.import','admin'),
        ('schedule_template.manage','admin'),('schedule_template.manage','waka_kurikulum'),
        ('schedule.view','admin'),('schedule.view','waka_kurikulum'),
        ('schedule.view','waka_kesiswaan'),('schedule.view','guru_mapel'),
        ('schedule.view','wali_kelas'),('schedule.view','siswa_inti'),('schedule.view','siswa'),
        ('schedule.update','admin'),('schedule.update','waka_kurikulum'),
        ('schedule.delete','admin'),
        ('school_holiday.view','admin'),('school_holiday.view','waka_kurikulum'),
        ('school_holiday.view','waka_kesiswaan'),('school_holiday.view','guru_mapel'),
        ('school_holiday.view','wali_kelas'),('school_holiday.view','siswa_inti'),
        ('school_holiday.view','siswa'),
        ('school_holiday.manage','admin'),('school_holiday.manage','waka_kurikulum'),
        ('school_activity.view','admin'),('school_activity.view','waka_kurikulum'),
        ('school_activity.view','waka_kesiswaan'),('school_activity.view','guru_mapel'),
        ('school_activity.view','wali_kelas'),('school_activity.view','siswa_inti'),
        ('school_activity.view','siswa'),
        ('school_activity.manage','admin'),('school_activity.manage','waka_kurikulum'),
        -- Epic 5
        ('attendance.input','guru_mapel'),
        ('attendance.input_fallback','wali_kelas'),
        ('attendance.edit','admin'),('attendance.edit','waka_kurikulum'),
        ('attendance.edit','wali_kelas'),('attendance.edit','guru_mapel'),
        ('attendance.view','admin'),('attendance.view','waka_kurikulum'),
        ('attendance.view','waka_kesiswaan'),('attendance.view','guru_mapel'),
        ('attendance.view','wali_kelas'),('attendance.view','siswa_inti'),
        ('attendance.view','siswa'),
        ('attendance.recap','admin'),('attendance.recap','waka_kurikulum'),
        ('attendance.recap','waka_kesiswaan'),('attendance.recap','guru_mapel'),
        ('attendance.recap','wali_kelas'),
        ('attendance.export','admin'),('attendance.export','waka_kurikulum'),
        ('attendance.export','waka_kesiswaan'),('attendance.export','guru_mapel'),
        ('attendance.export','wali_kelas'),
        ('leave_request.submit','siswa'),('leave_request.submit','siswa_inti'),
        ('leave_request.view','siswa'),('leave_request.view','siswa_inti'),
        ('leave_request.view','wali_kelas'),
        ('leave_request.review','wali_kelas'),
        ('leave_request.view_class_summary','siswa'),
        ('leave_request.view_class_summary','siswa_inti'),
        ('leave_request.view_class_summary','wali_kelas'),
        ('permission_letter.upload','siswa_inti'),
        ('permission_letter.view','admin'),('permission_letter.view','waka_kurikulum'),
        ('permission_letter.view','waka_kesiswaan'),('permission_letter.view','wali_kelas'),
        ('permission_letter.view','guru_mapel'),('permission_letter.view','siswa_inti'),
        -- Epic 6
        ('teacher_attendance.generate_qr','siswa_inti'),
        ('teacher_attendance.generate_qr','wali_kelas'),
        ('teacher_attendance.confirm','guru_mapel'),
        ('teacher_attendance.view','admin'),('teacher_attendance.view','waka_kurikulum'),
        ('teacher_attendance.view','guru_mapel'),
        ('teacher_attendance.annotate','admin'),('teacher_attendance.annotate','waka_kurikulum'),
        ('teacher_attendance.correct','admin'),('teacher_attendance.correct','waka_kurikulum'),
        ('teacher_attendance.export','admin'),('teacher_attendance.export','waka_kurikulum'),
        ('teacher_attendance.export','guru_mapel'),
        -- Epic 7
        ('journal.fill','guru_mapel'),('journal.view_own','guru_mapel'),
        ('journal.view_all','admin'),('journal.view_all','waka_kurikulum'),
        ('journal.correct','admin'),
        -- Epic 8
        ('activity_attendance.view_participants','wali_kelas'),
        ('activity_attendance.view_participants','admin'),
        ('activity_attendance.view_participants','waka_kurikulum'),
        ('activity_attendance.view_participants','waka_kesiswaan'),
        ('activity_attendance.input','wali_kelas'),
        ('activity_attendance.view_class','wali_kelas'),
        ('activity_attendance.export_class','wali_kelas'),
        ('activity_attendance.view_all','admin'),
        ('activity_attendance.view_all','waka_kurikulum'),
        ('activity_attendance.view_all','waka_kesiswaan'),
        ('activity_attendance.correct','admin'),
        ('activity_attendance.correct','waka_kurikulum'),
        -- Epic 9
        ('homeroom.assign','admin'),
        ('homeroom.view','admin'),('homeroom.view','waka_kurikulum'),
        ('homeroom.view','waka_kesiswaan'),
        ('class_member.invite','wali_kelas'),
        ('siswa_inti.assign','wali_kelas'),
        ('class_member.view','wali_kelas'),('class_member.view','siswa_inti'),
        ('class_member.view','siswa'),
        -- Epic 10
        ('academic_year.migrate','waka_kurikulum'),
        ('academic_year.view_migration_history','admin'),
        ('academic_year.view_migration_history','waka_kurikulum'),
        -- Epic 11
        ('report.view_all','admin'),('report.view_all','waka_kurikulum'),
        ('report.view_kesiswaan','waka_kesiswaan'),
        ('report.export','admin'),('report.export','waka_kurikulum'),
        ('report.export','waka_kesiswaan'),('report.export','guru_mapel'),
        ('report.export','wali_kelas'),
        ('report.view_self','guru_mapel'),
        ('report.view_class','wali_kelas'),
        -- Epic 12
        ('notification.view','admin'),('notification.view','waka_kurikulum'),
        ('notification.view','waka_kesiswaan'),('notification.view','guru_mapel'),
        ('notification.view','wali_kelas'),('notification.view','siswa_inti'),
        ('notification.view','siswa'),
        ('notification.mark_read','admin'),('notification.mark_read','waka_kurikulum'),
        ('notification.mark_read','waka_kesiswaan'),('notification.mark_read','guru_mapel'),
        ('notification.mark_read','wali_kelas'),('notification.mark_read','siswa_inti'),
        ('notification.mark_read','siswa'),
        -- Epic 13
        ('activity_log.view','admin')
       ) AS m(code, role_name)
  JOIN permissions p ON p.code = m.code
  JOIN roles r ON r.name = m.role_name;

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT count(*) FROM permissions;        -- 76
--   SELECT count(*) FROM role_permissions;   -- 184
--   SELECT r.name, count(*) FROM role_permissions rp
--     JOIN roles r ON r.id = rp.role_id GROUP BY r.name ORDER BY r.name;
-- =============================================================================
