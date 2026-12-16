-- MH-24. Install before starting the updated backend. No historical pop-ups.
BEGIN IMMEDIATE;
CREATE TABLE IF NOT EXISTS hike_resolutions (
  resolution_id INTEGER PRIMARY KEY,
  hID INTEGER NOT NULL UNIQUE REFERENCES hikes(hID) ON DELETE CASCADE,
  email_state TEXT NOT NULL DEFAULT 'pending'
    CHECK (email_state IN ('pending','sending','sent','failed','cancelled')),
  attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  next_attempt_at TEXT, claimed_at TEXT, sent_at TEXT, last_error TEXT
) STRICT;
CREATE TABLE IF NOT EXISTS hike_resolution_acks (
  resolution_id INTEGER NOT NULL REFERENCES hike_resolutions(resolution_id) ON DELETE CASCADE,
  uID INTEGER NOT NULL REFERENCES users(uID) ON DELETE CASCADE,
  PRIMARY KEY (resolution_id, uID)
) STRICT;

-- Create one durable event in the same transaction as the first safe return.
CREATE TRIGGER IF NOT EXISTS record_safe_return
AFTER UPDATE OF returned_at ON hikes
WHEN OLD.returned_at IS NULL AND NEW.returned_at IS NOT NULL
  AND NEW.returned_at >= NEW.departure_time
  AND EXISTS (SELECT 1 FROM overdue_alerts WHERE hID = NEW.hID)
BEGIN
  INSERT INTO hike_resolutions(hID) VALUES (NEW.hID) ON CONFLICT(hID) DO NOTHING;
  UPDATE overdue_alerts SET email_state = 'cancelled', next_attempt_at = NULL
    WHERE hID = NEW.hID AND email_state IN ('pending', 'failed');
END;
COMMIT;