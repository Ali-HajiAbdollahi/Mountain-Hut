-- MH-22: a hiker can complete a hike before it starts, which cancels it. returned_at may now be
-- earlier than departure_time, so the CHECK (returned_at >= departure_time) is removed.
-- SQLite cannot drop a CHECK, so the table is rebuilt. Foreign keys must be OFF during the
-- rebuild (this pragma has no effect inside a transaction): dropping hikes would otherwise
-- delete the waypoints and party rows of every hike through ON DELETE CASCADE.
-- No data is lost: every row is copied unchanged. Running the migration again changes nothing.
PRAGMA foreign_keys = OFF;
BEGIN IMMEDIATE;

DROP TABLE IF EXISTS hikes_new;

CREATE TABLE hikes_new (
  hID              INTEGER PRIMARY KEY,
  uID              INTEGER NOT NULL REFERENCES users(uID),
  destination      TEXT    NOT NULL,
  route            TEXT    NOT NULL,
  departure_time   TEXT    NOT NULL,
  expected_return  TEXT    NOT NULL,
  returned_at      TEXT,
  created_at       TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CHECK (expected_return > departure_time)
) STRICT;

INSERT INTO hikes_new
  (hID, uID, destination, route, departure_time, expected_return, returned_at, created_at)
SELECT
  hID, uID, destination, route, departure_time, expected_return, returned_at, created_at
FROM hikes;

DROP TABLE hikes;
ALTER TABLE hikes_new RENAME TO hikes;

CREATE INDEX IF NOT EXISTS idx_hikes_user
  ON hikes(uID);

CREATE INDEX IF NOT EXISTS idx_hikes_active
  ON hikes(expected_return)
  WHERE returned_at IS NULL;

COMMIT;
PRAGMA foreign_keys = ON;
