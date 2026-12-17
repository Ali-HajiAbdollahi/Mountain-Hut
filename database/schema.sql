-- Mountain Hut — SQLite schema
-- Remember: PRAGMA foreign_keys = ON must be run on EVERY connection.
PRAGMA foreign_keys = ON;
 
-- Registered users only (hikers with an account, employees and wardens).
-- Temporary hikers (MH-07) are NOT stored here: they live only in bookings.
CREATE TABLE users (
  uID       INTEGER PRIMARY KEY,
  name      TEXT    NOT NULL,
  email     TEXT    NOT NULL UNIQUE COLLATE NOCASE,
  phone     TEXT,
  role      TEXT    NOT NULL DEFAULT 'hiker' CHECK (role IN ('hiker', 'employee', 'warden')),
  password  TEXT,                      -- hash; NULL = profile created by an employee (MH-07), login not yet enabled
  salt      TEXT,
  -- 1 = account created by an employee with a random password: it must be changed at the next login (MH-07)
  must_change_password INTEGER NOT NULL DEFAULT 0 CHECK (must_change_password IN (0, 1)),
  -- Optional hiker details given at registration (context: "Hiker Information"), e.g. "registered
  -- mountain guide". The emergency contact is shown to the warden for an overdue hike (MH-25):
  -- name and phone are given together or not at all.
  notes                    TEXT CHECK (notes IS NULL OR length(trim(notes)) > 0),
  emergency_contact_name   TEXT CHECK (emergency_contact_name IS NULL OR length(trim(emergency_contact_name)) > 0),
  emergency_contact_phone  TEXT CHECK (emergency_contact_phone IS NULL OR length(trim(emergency_contact_phone)) > 0),
  CHECK ((emergency_contact_name IS NULL) = (emergency_contact_phone IS NULL))
) STRICT;

-- Password recovery by email (MH-07). Only the SHA-256 of the token is stored; a token is valid
-- until expires_at (24 hours after issue) and can be used once (used_at). Times are UTC ISO 8601.
CREATE TABLE password_resets (
  token_hash  TEXT    PRIMARY KEY,
  uID         INTEGER NOT NULL REFERENCES users(uID) ON DELETE CASCADE,
  expires_at  TEXT    NOT NULL,
  used_at     TEXT
) STRICT;
CREATE INDEX idx_password_resets_user ON password_resets(uID);
 
-- Slots with flexible start and duration (MH-02). Dates in ISO 8601: 'YYYY-MM-DD HH:MM'.
CREATE TABLE timeslots (
  tsID        INTEGER PRIMARY KEY,
  start_time  TEXT NOT NULL,
  end_time    TEXT NOT NULL,
  CHECK (end_time > start_time),
  UNIQUE (start_time, end_time)
) STRICT;

-- Menu published for each slot (MH-10, shown to users in MH-11).
-- At most one menu per slot; it is deleted together with the slot.
CREATE TABLE slot_menus (
  tsID INTEGER PRIMARY KEY REFERENCES timeslots(tsID) ON DELETE CASCADE,
  menu TEXT NOT NULL CHECK (length(trim(menu)) > 0)
) STRICT;

-- Table layout specific to each slot (no fixed set, MH-02).
-- Slot capacity = SUM(seats).
CREATE TABLE slot_tables (
  tsID      INTEGER NOT NULL REFERENCES timeslots(tsID) ON DELETE CASCADE,
  table_no  INTEGER NOT NULL,
  seats     INTEGER NOT NULL CHECK (seats > 0),
  PRIMARY KEY (tsID, table_no)
) STRICT;

-- uID NULL  => temporary hiker (entered by an employee, MH-07)
-- contact_* => booking contact, always present (prefilled from the profile if registered)
CREATE TABLE bookings (
  bID            INTEGER PRIMARY KEY,
  tsID           INTEGER NOT NULL REFERENCES timeslots(tsID),
  uID            INTEGER REFERENCES users(uID),
  contact_name   TEXT    NOT NULL,
  contact_phone  TEXT,
  n_people       INTEGER NOT NULL CHECK (n_people > 0),
  created_at     TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  created_by     INTEGER REFERENCES users(uID),   -- employee, NULL if booked via the web
  -- Last change (MH-13) and cancellation by the staff (MH-15), in UTC like created_at.
  -- cancelled_at NULL => the booking is active. A hiker who cancels their own booking deletes it (MH-08).
  updated_at     TEXT,
  updated_by     INTEGER REFERENCES users(uID) CHECK ((updated_at IS NULL) = (updated_by IS NULL)),
  cancelled_at   TEXT,
  cancelled_by   INTEGER REFERENCES users(uID) CHECK ((cancelled_at IS NULL) = (cancelled_by IS NULL)),
  cancel_reason  TEXT CHECK (cancel_reason IS NULL OR (cancelled_at IS NOT NULL AND length(trim(cancel_reason)) > 0)),
  UNIQUE (bID, tsID)                               -- needed as target of the composite FK below
) STRICT;
 
-- How many seats of which table each booking occupies 
-- (MH-01: party over several tables,
-- MH-04: partially occupied tables).
CREATE TABLE booking_tables (
  bID       INTEGER NOT NULL,
  tsID      INTEGER NOT NULL,
  table_no  INTEGER NOT NULL,
  seats     INTEGER NOT NULL CHECK (seats > 0),
  PRIMARY KEY (bID, table_no),
  -- ensures tsID matches the booking's own slot
  FOREIGN KEY (bID, tsID)       REFERENCES bookings(bID, tsID) ON DELETE CASCADE,
  -- ensures the table exists in that slot
  FOREIGN KEY (tsID, table_no)  REFERENCES slot_tables(tsID, table_no)
) STRICT;
 
-- Requirements for subgroups of the party (MH-05).
CREATE TABLE booking_requirements (
  rID          INTEGER PRIMARY KEY,
  bID          INTEGER NOT NULL REFERENCES bookings(bID) ON DELETE CASCADE,
  n_people     INTEGER CHECK (n_people > 0),
  description  TEXT    NOT NULL,
  allergy      INTEGER NOT NULL DEFAULT 0 CHECK (allergy IN (0, 1))
) STRICT;
 
-- Hikes registered by hikers before departure (MH-20), monitored by employees (MH-21).
-- returned_at NULL => hiker not back yet: the hike is active once departure_time has passed,
-- and overdue once expected_return has passed.
-- returned_at set => the hike is closed. If it is earlier than departure_time, the hiker
-- completed the hike before it started, which means it was cancelled (MH-22).
CREATE TABLE hikes (
  hID              INTEGER PRIMARY KEY,
  uID              INTEGER NOT NULL REFERENCES users(uID),
  destination      TEXT    NOT NULL,
  route            TEXT    NOT NULL,         -- e.g. 'via the Chiaretto lake'
  departure_time   TEXT    NOT NULL,         -- 'YYYY-MM-DD HH:MM', like timeslots
  expected_return  TEXT    NOT NULL,
  returned_at      TEXT,
  party_size       INTEGER CHECK (party_size IS NULL OR (party_size >= 1 AND party_size <= 100)),
  created_at       TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CHECK (expected_return > departure_time)
) STRICT;
 
-- Optional intermediate passage points of a hike, in order.
CREATE TABLE hike_waypoints (
  hID       INTEGER NOT NULL REFERENCES hikes(hID) ON DELETE CASCADE,
  position  INTEGER NOT NULL CHECK (position > 0),
  name      TEXT    NOT NULL,
  PRIMARY KEY (hID, position)
) STRICT;

-- People of the party of a hike, in order (MH-23, MH-260). The list may be partial: hikes.party_size
-- can be larger than the number of rows. NULL party_size and no rows => party unknown.
CREATE TABLE hike_participants (
  hID       INTEGER NOT NULL REFERENCES hikes(hID) ON DELETE CASCADE,
  position  INTEGER NOT NULL CHECK (position > 0),
  name      TEXT    NOT NULL CHECK (length(trim(name)) > 0),
  phone     TEXT    CHECK (phone IS NULL OR length(trim(phone)) > 0),
  PRIMARY KEY (hID, position)
) STRICT;

-- Prevents assigning a table more seats than it has.
CREATE TRIGGER booking_tables_capacity_ins
BEFORE INSERT ON booking_tables
BEGIN
  SELECT RAISE(ABORT, 'table capacity exceeded')
  WHERE NEW.seats + COALESCE((SELECT SUM(seats) FROM booking_tables
                              WHERE tsID = NEW.tsID AND table_no = NEW.table_no), 0)
        > (SELECT seats FROM slot_tables
           WHERE tsID = NEW.tsID AND table_no = NEW.table_no);
END;
 
CREATE TRIGGER booking_tables_capacity_upd
BEFORE UPDATE OF seats, tsID, table_no ON booking_tables
BEGIN
  SELECT RAISE(ABORT, 'table capacity exceeded')
  WHERE NEW.seats + COALESCE((SELECT SUM(seats) FROM booking_tables
                              WHERE tsID = NEW.tsID AND table_no = NEW.table_no
                                AND NOT (bID = OLD.bID AND table_no = OLD.table_no)), 0)
        > (SELECT seats FROM slot_tables
           WHERE tsID = NEW.tsID AND table_no = NEW.table_no);
END;
 
-- Prevents reducing a table's seats below the already booked ones (MH-02).
CREATE TRIGGER slot_tables_capacity_upd
BEFORE UPDATE OF seats ON slot_tables
BEGIN
  SELECT RAISE(ABORT, 'table capacity below booked seats')
  WHERE NEW.seats < COALESCE((SELECT SUM(seats) FROM booking_tables
                              WHERE tsID = OLD.tsID AND table_no = OLD.table_no), 0);
END;

CREATE INDEX idx_bookings_ts        ON bookings(tsID);
CREATE INDEX idx_bookings_user      ON bookings(uID);
CREATE INDEX idx_booking_tables_tab ON booking_tables(tsID, table_no);
CREATE INDEX idx_requirements_bk    ON booking_requirements(bID);
CREATE INDEX idx_users_name         ON users(name);
CREATE INDEX idx_users_phone        ON users(phone);
CREATE INDEX idx_hikes_user         ON hikes(uID);
-- Only hikes not yet closed, ordered by expected return (MH-21).
CREATE INDEX idx_hikes_active       ON hikes(expected_return) WHERE returned_at IS NULL;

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

-- MH-24. Install before starting the updated backend. No historical pop-ups.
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