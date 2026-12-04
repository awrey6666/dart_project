-- =============================================================================
-- Ուսում (Usoum) — migration 2: student management
--
--   * accounts.avatar     — profile picture file name inside <db folder>\avatars
--                           (NULL = default avatar). Images are never stored in SQL.
--   * accounts.is_blocked — the admin can block a single student account.
--   * study_subjects.owner_id — every student has an own study planner. Lessons,
--     notes, homework, exams and grades belong to a subject, so they inherit the
--     owner through their existing FOREIGN KEY. Deleting an account deletes the
--     planner of that account (ON DELETE CASCADE).
--
-- Existing rows are kept. Planner rows created before this migration were shared
-- by everyone on the PC; they are given to the remembered (last signed-in)
-- account, or to the oldest account if nobody is remembered. Without accounts
-- they stay unowned until the legacy import / first owner claims them.
-- Academic statistics (GPA, averages, accuracy) are not stored anywhere: they
-- are computed from real grades and answers and are NULL while no data exists.
-- =============================================================================

ALTER TABLE accounts ADD COLUMN avatar TEXT
  CHECK (avatar IS NULL OR (length(avatar) BETWEEN 1 AND 128 AND avatar NOT GLOB '*[/\:]*'));

ALTER TABLE accounts ADD COLUMN is_blocked INTEGER NOT NULL DEFAULT 0
  CHECK (is_blocked IN (0, 1));

ALTER TABLE study_subjects ADD COLUMN owner_id TEXT
  REFERENCES accounts(id) ON DELETE CASCADE;

CREATE INDEX IF NOT EXISTS idx_study_subjects_owner ON study_subjects(owner_id, position);

UPDATE study_subjects
SET owner_id = COALESCE(
  (SELECT a.id FROM accounts a
     JOIN meta m ON m.key = 'learn.currentUserId' AND m.value = a.id),
  (SELECT id FROM accounts ORDER BY created_at, rowid LIMIT 1)
)
WHERE owner_id IS NULL;
