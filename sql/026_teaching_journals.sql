-- =============================================================================
-- E-Absensi - 026: Tabel teaching_journals (Epic 7)
-- PostgreSQL (target: PostgreSQL 12+; diuji pada PostgreSQL 18)
--
-- Jalankan:
--   psql -U akyrr -d absensi -v ON_ERROR_STOP=1 -f database\sql\026_teaching_journals.sql
--
-- Isi perubahan:
--   1. Tabel teaching_journals: satu baris per jadwal (UNIQUE schedule_id).
--   2. materi dan deskripsi_kegiatan wajib tidak kosong.
--   3. filled_at = waktu pengisian pertama; updated_at untuk koreksi Admin.
--   4. Trigger updated_at memakai fn_set_updated_at dari 001.
--
-- Catatan:
--   - Guru/kelas/mapel/tanggal diturunkan dari schedules; tidak disimpan ulang.
--   - Berlaku untuk jadwal bertipe pelajaran DAN kegiatan (Epic 7 tidak membatasi tipe).
--   - Jurnal TIDAK bergantung pada teacher_attendances (Epic 6) - guru yang tidak
--     hadir tetap wajib mengisi jurnal.
--   - Batas "hari yang sama" untuk edit guru divalidasi Backend (tanggal jadwal
--     vs tanggal submit server); tidak dipasang CHECK di DB.
--   - Kolom version tidak dipakai; koreksi memakai updated_at sesuai PRD F7.4.
--
-- Idempotent: CREATE TABLE/INDEX IF NOT EXISTS, DROP TRIGGER IF EXISTS,
-- CREATE OR REPLACE FUNCTION.
-- =============================================================================
\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE IF NOT EXISTS teaching_journals (
    id                 bigint       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    schedule_id        bigint       NOT NULL,
    materi             varchar(255) NOT NULL,
    deskripsi_kegiatan text         NOT NULL,
    filled_at          timestamptz  NOT NULL DEFAULT now(),
    updated_at         timestamptz  NOT NULL DEFAULT now(),

    CONSTRAINT uq_teaching_journals_schedule UNIQUE (schedule_id),
    CONSTRAINT ck_teaching_journals_materi
        CHECK (btrim(materi) <> ''),
    CONSTRAINT ck_teaching_journals_deskripsi
        CHECK (btrim(deskripsi_kegiatan) <> ''),
    CONSTRAINT fk_teaching_journals_schedule FOREIGN KEY (schedule_id)
        REFERENCES schedules (id) ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS ix_teaching_journals_filled_at
    ON teaching_journals (filled_at DESC);

DROP TRIGGER IF EXISTS trg_teaching_journals_updated_at ON teaching_journals;
CREATE TRIGGER trg_teaching_journals_updated_at
    BEFORE UPDATE ON teaching_journals
    FOR EACH ROW EXECUTE FUNCTION fn_set_updated_at();

-- filled_at selalu "pengisian pertama": dijaga saat UPDATE agar perubahan
-- koreksi Admin tidak menggeser waktu pengisian asli.
CREATE OR REPLACE FUNCTION fn_teaching_journals_keep_filled_at() RETURNS trigger AS $$
BEGIN
    NEW.filled_at := OLD.filled_at;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_teaching_journals_keep_filled_at ON teaching_journals;
CREATE TRIGGER trg_teaching_journals_keep_filled_at
    BEFORE UPDATE ON teaching_journals
    FOR EACH ROW EXECUTE FUNCTION fn_teaching_journals_keep_filled_at();

COMMENT ON TABLE  teaching_journals IS 'Jurnal mengajar per jadwal (Epic 7). Satu baris per schedule_id; guru diturunkan dari schedules.teacher_id.';
COMMENT ON COLUMN teaching_journals.schedule_id IS 'Jadwal terkait; unik. Berlaku untuk pelajaran dan kegiatan. FK RESTRICT.';
COMMENT ON COLUMN teaching_journals.materi IS 'Judul/topik singkat; wajib tidak kosong.';
COMMENT ON COLUMN teaching_journals.deskripsi_kegiatan IS 'Uraian kegiatan pembelajaran; wajib tidak kosong.';
COMMENT ON COLUMN teaching_journals.filled_at IS 'Waktu pengisian pertama; dijaga tetap saat koreksi.';

COMMIT;

-- =============================================================================
-- Verifikasi ringkas:
--   SELECT count(*) FROM teaching_journals;                 -- 0
--   SELECT conname, contype FROM pg_constraint
--    WHERE conrelid = 'teaching_journals'::regclass ORDER BY conname;
-- =============================================================================
