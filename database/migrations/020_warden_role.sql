-- Existing Sprint 4 databases only, after 018 and 019. Run once.
-- Keep the users table and all its foreign key relationships in place.
BEGIN IMMEDIATE;
ALTER TABLE users RENAME COLUMN role TO previous_role;
ALTER TABLE users ADD COLUMN role TEXT NOT NULL DEFAULT 'hiker'
  CHECK (role IN ('hiker', 'employee', 'warden'));
UPDATE users SET role = previous_role WHERE previous_role IS NOT NULL;
ALTER TABLE users DROP COLUMN previous_role;
COMMIT;