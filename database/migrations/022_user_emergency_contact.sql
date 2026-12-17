-- MH-25: optional notes and emergency contact of a hiker, given at registration and shown to the
-- warden for an overdue hike. The emergency contact has a name and a phone, given together or not
-- at all; no value can be blank. Existing users keep NULL in all three columns.
-- Run it once, after 021: SQLite cannot add a column twice.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;

ALTER TABLE users ADD COLUMN notes TEXT
  CHECK (notes IS NULL OR length(trim(notes)) > 0);
ALTER TABLE users ADD COLUMN emergency_contact_name TEXT
  CHECK (emergency_contact_name IS NULL OR length(trim(emergency_contact_name)) > 0);
ALTER TABLE users ADD COLUMN emergency_contact_phone TEXT
  CHECK (emergency_contact_phone IS NULL OR length(trim(emergency_contact_phone)) > 0)
  CHECK ((emergency_contact_name IS NULL) = (emergency_contact_phone IS NULL));

COMMIT;
