-- =============================================================================
-- E-Absensi - 048: Akun dummy untuk API testing (satu akun per role)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\048_dummy_accounts.sql
--
-- Isi perubahan:
--   1. 1 tahun ajaran demo, 1 mapel demo, 1 kelas demo.
--   2. 7 akun dummy, masing-masing memegang tepat satu role.
--   3. Profil teachers untuk guru_mapel dan wali_kelas.
--   4. Profil students untuk siswa dan siswa_inti.
--   5. Wali kelas demo ditugaskan ke kelas demo.
--
-- Password semua akun: 12345
-- Domain email: @example.com (reserved RFC 2606; OTP tidak masuk inbox nyata)
--
-- Akun:
--   admin@example.com          -> admin
--   waka.kurikulum@example.com -> waka_kurikulum
--   waka.kesiswaan@example.com -> waka_kesiswaan
--   guru@example.com           -> guru_mapel
--   wali@example.com           -> wali_kelas
--   siswa.inti@example.com     -> siswa_inti
--   siswa@example.com          -> siswa
--
-- Catatan:
--   - Data demo, bukan data produksi. Jangan dijalankan di DB produksi.
--   - Idempotent: aman dijalankan berulang; akun yang sudah ada tidak diduplikasi.
--   - Password tidak diubah saat migrasi diulang (baris users tidak di-update).
--   - Tahun ajaran demo hanya diaktifkan bila belum ada tahun ajaran aktif.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Tahun ajaran, mapel, dan kelas demo
-- ---------------------------------------------------------------------------
INSERT INTO academic_years (name, semester, start_date, is_active)
SELECT '2026/2027', 1, DATE '2026-07-01',
       NOT EXISTS (SELECT 1 FROM academic_years WHERE is_active = true)
WHERE NOT EXISTS (SELECT 1 FROM academic_years WHERE name = '2026/2027');

INSERT INTO subjects (code, name)
SELECT 'DEMO-MTK', 'Matematika (Demo)'
WHERE NOT EXISTS (SELECT 1 FROM subjects WHERE code = 'DEMO-MTK');

-- ---------------------------------------------------------------------------
-- 2. Akun dummy (password: 12345)
-- ---------------------------------------------------------------------------
INSERT INTO users (name, email, username, password_hash)
SELECT v.name, v.email, v.username, v.password_hash
FROM (VALUES
    ('Admin Demo',           'admin@example.com',          'admin',
     '$2a$10$2l4D7oMK3k/0olEUSEMqc.4RttmxyAagw5SKd.vFPKCMWmNdc.bti'),
    ('Waka Kurikulum Demo',  'waka.kurikulum@example.com', 'wakakur',
     '$2a$10$2l4D7oMK3k/0olEUSEMqc.4RttmxyAagw5SKd.vFPKCMWmNdc.bti'),
    ('Waka Kesiswaan Demo',  'waka.kesiswaan@example.com', 'wakasis',
     '$2a$10$2l4D7oMK3k/0olEUSEMqc.4RttmxyAagw5SKd.vFPKCMWmNdc.bti'),
    ('Guru Mapel Demo',      'guru@example.com',           'guru',
     '$2a$10$2l4D7oMK3k/0olEUSEMqc.4RttmxyAagw5SKd.vFPKCMWmNdc.bti'),
    ('Wali Kelas Demo',      'wali@example.com',           'wali',
     '$2a$10$2l4D7oMK3k/0olEUSEMqc.4RttmxyAagw5SKd.vFPKCMWmNdc.bti'),
    ('Siswa Inti Demo',      'siswa.inti@example.com',     'siswainti',
     '$2a$10$2l4D7oMK3k/0olEUSEMqc.4RttmxyAagw5SKd.vFPKCMWmNdc.bti'),
    ('Siswa Demo',           'siswa@example.com',          'siswa',
     '$2a$10$2l4D7oMK3k/0olEUSEMqc.4RttmxyAagw5SKd.vFPKCMWmNdc.bti')
) AS v(name, email, username, password_hash)
WHERE NOT EXISTS (SELECT 1 FROM users u WHERE u.email = v.email)
ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------------
-- 3. Role per akun (tepat satu role per akun demo)
-- ---------------------------------------------------------------------------
INSERT INTO user_roles (user_id, role_id)
SELECT u.id, r.id
FROM (VALUES
    ('admin@example.com',          'admin'),
    ('waka.kurikulum@example.com', 'waka_kurikulum'),
    ('waka.kesiswaan@example.com', 'waka_kesiswaan'),
    ('guru@example.com',           'guru_mapel'),
    ('wali@example.com',           'wali_kelas'),
    ('siswa.inti@example.com',     'siswa_inti'),
    ('siswa@example.com',          'siswa')
) AS m(email, role_name)
JOIN users u ON u.email = m.email
JOIN roles r ON r.name = m.role_name
ON CONFLICT (user_id, role_id) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 4. Profil guru untuk akun guru_mapel dan wali_kelas
-- ---------------------------------------------------------------------------
INSERT INTO teachers (user_id, nip)
SELECT u.id, v.nip
FROM (VALUES
    ('guru@example.com', 'DEMO-NIP-001'),
    ('wali@example.com', 'DEMO-NIP-002')
) AS v(email, nip)
JOIN users u ON u.email = v.email
ON CONFLICT DO NOTHING;

INSERT INTO teacher_subjects (teacher_id, subject_id)
SELECT t.id, s.id
FROM teachers t
JOIN users u ON u.id = t.user_id
CROSS JOIN subjects s
WHERE u.email IN ('guru@example.com', 'wali@example.com')
  AND s.code = 'DEMO-MTK'
ON CONFLICT (teacher_id, subject_id) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 5. Kelas demo + wali kelas
-- ---------------------------------------------------------------------------
INSERT INTO classes (name, grade_level, academic_year_id, wali_kelas_user_id, is_active)
SELECT 'X Demo', 10, ay.id, w.id, true
FROM academic_years ay
JOIN users w ON w.email = 'wali@example.com'
WHERE ay.name = '2026/2027'
  AND NOT EXISTS (
      SELECT 1 FROM classes c
       WHERE c.name = 'X Demo' AND c.academic_year_id = ay.id
  );

UPDATE classes c
   SET wali_kelas_user_id = w.id
  FROM academic_years ay, users w
 WHERE ay.name = '2026/2027'
   AND w.email = 'wali@example.com'
   AND c.name = 'X Demo'
   AND c.academic_year_id = ay.id
   AND c.wali_kelas_user_id IS NULL;

-- ---------------------------------------------------------------------------
-- 6. Profil siswa untuk akun siswa dan siswa_inti
-- ---------------------------------------------------------------------------
INSERT INTO students (user_id, nisn, class_id, siswa_inti_position)
SELECT u.id, v.nisn, c.id, v.position
FROM (VALUES
    ('siswa.inti@example.com', '0000000001', 'ketua_kelas'::varchar),
    ('siswa@example.com',      '0000000002', NULL::varchar)
) AS v(email, nisn, position)
JOIN users u ON u.email = v.email
JOIN academic_years ay ON ay.name = '2026/2027'
JOIN classes c ON c.name = 'X Demo' AND c.academic_year_id = ay.id
WHERE NOT EXISTS (SELECT 1 FROM students s WHERE s.user_id = u.id);

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT u.email, u.username, string_agg(r.name, ',') AS roles
--     FROM users u
--     JOIN user_roles ur ON ur.user_id = u.id
--     JOIN roles r ON r.id = ur.role_id
--    WHERE u.email LIKE '%@example.com'
--    GROUP BY u.email, u.username ORDER BY u.email;
-- =============================================================================
