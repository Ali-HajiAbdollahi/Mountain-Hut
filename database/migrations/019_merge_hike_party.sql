-- MH-260: a single table for the party of a hike.
-- hike_participants (MH-23) is the table the server reads and writes. hike_party_members (MH-72)
-- was never written by the server: it only holds the owners copied in by its own migration
-- (015_hike_party_members.sql), which the API already ignored. It is dropped.
-- hike_participants takes over its stricter rule on phones: NULL or not blank. It is rebuilt,
-- because SQLite cannot add a CHECK to an existing column; a blank phone becomes NULL.
-- party_size is stored for every hike with participants: the hikes registered before the column
-- existed get the number of their participants. A hike without participants keeps NULL (unknown).
-- Run it once, after 017: running it again changes nothing.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;

CREATE TABLE hike_participants_new (
  hID       INTEGER NOT NULL REFERENCES hikes(hID) ON DELETE CASCADE,
  position  INTEGER NOT NULL CHECK (position > 0),
  name      TEXT    NOT NULL CHECK (length(trim(name)) > 0),
  phone     TEXT    CHECK (phone IS NULL OR length(trim(phone)) > 0),
  PRIMARY KEY (hID, position)
) STRICT;

INSERT INTO hike_participants_new (hID, position, name, phone)
SELECT hID, position, name, CASE WHEN length(trim(phone)) > 0 THEN phone END
FROM hike_participants;

DROP TABLE hike_participants;
ALTER TABLE hike_participants_new RENAME TO hike_participants;

DROP TABLE IF EXISTS hike_party_members;

UPDATE hikes
SET party_size = (SELECT COUNT(*) FROM hike_participants AS p WHERE p.hID = hikes.hID)
WHERE party_size IS NULL
  AND EXISTS (SELECT 1 FROM hike_participants AS p WHERE p.hID = hikes.hID);

COMMIT;
