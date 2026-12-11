-- MH-253: bookings keep their history. A booking cancelled by the staff (MH-15) is no longer
-- deleted: cancelled_at, cancelled_by and cancel_reason record the cancellation, so the hiker
-- can still see it (MH-14). cancelled_at NULL => the booking is active. updated_at and
-- updated_by record the last change (MH-13). Times are UTC 'YYYY-MM-DD HH:MM:SS', like created_at.
-- A hiker who cancels their own booking still deletes it (MH-08).
-- Existing bookings stay active and unchanged. Run it once: SQLite cannot add a column twice.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;

ALTER TABLE bookings ADD COLUMN updated_at TEXT;
ALTER TABLE bookings ADD COLUMN updated_by INTEGER REFERENCES users(uID)
  CHECK ((updated_at IS NULL) = (updated_by IS NULL));
ALTER TABLE bookings ADD COLUMN cancelled_at TEXT;
ALTER TABLE bookings ADD COLUMN cancelled_by INTEGER REFERENCES users(uID)
  CHECK ((cancelled_at IS NULL) = (cancelled_by IS NULL));
ALTER TABLE bookings ADD COLUMN cancel_reason TEXT
  CHECK (cancel_reason IS NULL OR (cancelled_at IS NOT NULL AND length(trim(cancel_reason)) > 0));

COMMIT;
