PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TABLE IF NOT EXISTS overdue_alerts (
  alert_id INTEGER PRIMARY KEY,
  hID INTEGER NOT NULL REFERENCES hikes(hID) ON DELETE CASCADE,
  threshold_hours INTEGER NOT NULL CHECK (threshold_hours IN (2,3,4,5,6)),
  created_at TEXT NOT NULL,
  email_state TEXT NOT NULL DEFAULT 'pending'
    CHECK (email_state IN ('pending','sending','sent','failed','cancelled')),
  attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  next_attempt_at TEXT,
  claimed_at TEXT,
  sent_at TEXT,
  last_error TEXT,
  UNIQUE (hID, threshold_hours)
) STRICT;
CREATE TABLE IF NOT EXISTS overdue_alert_acknowledgements (
  alert_id INTEGER NOT NULL REFERENCES overdue_alerts(alert_id) ON DELETE CASCADE,
  uID INTEGER NOT NULL REFERENCES users(uID) ON DELETE CASCADE,
  acknowledged_at TEXT NOT NULL,
  PRIMARY KEY (alert_id, uID)
) STRICT;
CREATE INDEX IF NOT EXISTS idx_alerts_delivery
  ON overdue_alerts(email_state, next_attempt_at);
COMMIT;