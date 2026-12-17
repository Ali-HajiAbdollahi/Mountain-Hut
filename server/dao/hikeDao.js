import { ConflictError } from '../errors.js';
import { slotTime } from '../domain/time.js';
import { isPastExpectedReturn } from '../domain/hikeStatus.js';
import { transaction } from './transaction.js';

export function createHikeDao(db) {
  // Local times use the same fixed-width format. Adjacent hikes are allowed.
  const overlapping = db.prepare(`
    SELECT 1 FROM hikes WHERE uID = ? AND returned_at IS NULL
      AND departure_time < ? AND expected_return > ? LIMIT 1
  `);
  const insertHike = db.prepare(`
    INSERT INTO hikes
      (uID, destination, route, departure_time, expected_return, party_size)
    VALUES (?, ?, ?, ?, ?, ?)
  `);
  const insertWaypoint = db.prepare(`
    INSERT INTO hike_waypoints (hID, position, name)
    VALUES (?, ?, ?)
  `);
  const insertParticipant = db.prepare(`
    INSERT INTO hike_participants (hID, position, name, phone)
    VALUES (?, ?, ?, ?)
  `);
  const activeHikes = db.prepare(`
    SELECT
      h.hID,
      u.name AS hiker_name,
      h.destination,
      h.route,
      h.expected_return
    FROM hikes AS h
    JOIN users AS u ON u.uID = h.uID
    WHERE h.departure_time <= ?
      AND h.returned_at IS NULL
    ORDER BY h.expected_return, h.hID
  `);
  const unreturnedHikes = db.prepare(`
    SELECT hID, expected_return
    FROM hikes
    WHERE returned_at IS NULL
    ORDER BY expected_return, hID
  `);
  const waypointsForHike = db.prepare(`
    SELECT position, name
    FROM hike_waypoints
    WHERE hID = ?
    ORDER BY position
  `);
  const participantsOfHike = db.prepare(`
    SELECT position, name, phone
    FROM hike_participants
    WHERE hID = ?
    ORDER BY position
  `);
  const partySizeOfHike = db.prepare('SELECT party_size FROM hikes WHERE hID = ?');
  // MH-74: the hike together with the contacts of the hiker who registered it.
  const hikeWithHiker = db.prepare(`
    SELECT h.*, u.name AS hiker_name, u.email AS hiker_email, u.phone AS hiker_phone,
      u.notes AS hiker_notes, u.emergency_contact_name, u.emergency_contact_phone
    FROM hikes AS h
    JOIN users AS u ON u.uID = h.uID
    WHERE h.hID = ?
  `);
  // A single UPDATE, so the first confirmation is never overwritten. The time may be before
  // departure_time: completing a hike before it starts cancels it (MH-22).
  const confirmOwnedReturn = db.prepare(`
    UPDATE hikes
    SET returned_at = ?
    WHERE hID = ?
      AND uID = ?
      AND returned_at IS NULL
  `);

  // The party of hike hID (MH-23, MH-260): the participants in order, phone only when known,
  // and party_size, which can be larger than the list. Migration 019 stores party_size for every
  // hike with participants; the count of the list is only a fallback. null => party unknown.
  function party(hID) {
    const participants = participantsOfHike.all(hID).map(({ position, name, phone }) =>
      phone === null ? { position, name } : { position, name, phone });
    const hike = partySizeOfHike.get(hID);
    return { participants, party_size: hike?.party_size ?? (participants.length || null) };
  }

  // Validate a new registration under the same write lock as the insert.
  function atomic(action, { registration } = {}) {
    return transaction(db, () => {
      if (registration) {
        const { uID, departure_time, expected_return } = registration;
        if (slotTime(departure_time).toMillis() <= Date.now()) {
          throw new ConflictError('The hike has already started');
        }
        if (overlapping.get(uID, expected_return, departure_time)) {
          throw new ConflictError('You already have an overlapping hike');
        }
      }
      return action();
    });
  }

  return {
    readParty: party,
    atomic,

    insert({ uID, destination, route, departure_time, expected_return, party_size }) {
      return Number(insertHike.run(
        uID,
        destination,
        route,
        departure_time,
        expected_return,
        party_size ?? null,
      ).lastInsertRowid);
    },

    addWaypoints(hID, waypoints) {
      waypoints.forEach((waypoint, index) => {
        insertWaypoint.run(hID, index + 1, waypoint.name);
      });
    },

    find(hID) {
      const hike = db.prepare('SELECT * FROM hikes WHERE hID = ?').get(hID);
      if (!hike) return undefined;

      const waypoints = db.prepare(`
        SELECT position, name
        FROM hike_waypoints
        WHERE hID = ?
        ORDER BY position
      `).all(hID);

      return { ...hike, waypoints, ...party(hID) };
    },

    // MH-74: what the warden passes on to the rescue services about hike hID. The hike with its
    // route and times, the contacts of the hiker who registered it (hiker: uID, name, email,
    // phone and notes, which may be null), their emergency contact ({name, phone} or null),
    // the waypoints in order and the party, as in find(). It does not
    // check whether the hike is overdue. undefined for an unknown hike.
    emergencyDetails(hID) {
      const row = hikeWithHiker.get(hID);
      if (!row) return undefined;
      const { hiker_name, hiker_email, hiker_phone, hiker_notes,
        emergency_contact_name, emergency_contact_phone, ...hike } = row;
      return {
        ...hike,
        hiker: { uID: hike.uID, name: hiker_name, email: hiker_email, phone: hiker_phone, notes: hiker_notes },
        // MH-25: the optional emergency contact of the hiker who registered the hike, or null
        emergency_contact: emergency_contact_name === null ? null
          : { name: emergency_contact_name, phone: emergency_contact_phone },
        waypoints: waypointsForHike.all(hID),
        ...party(hID),
      };
    },

    createWithParty(hike, waypoints, participants) {
      return atomic(() => {
        const hID = this.insert(hike);
        this.addWaypoints(hID, waypoints);
        this.addParticipants(hID, participants);
        return this.find(hID);
      }, { registration: hike });
    },

    // Saves the party of hike hID in the order given; a missing phone is stored as NULL. Call it
    // inside atomic(), together with insert(), so that an invalid participant also cancels the hike.
    addParticipants(hID, people) {
      people.forEach((person, index) =>
        insertParticipant.run(hID, index + 1, person.name, person.phone ?? null));
    },

    // Called inside atomic() after checking ownership and departure.
    updateParty(hID, { party_size, participants }) {
      db.prepare('UPDATE hikes SET party_size = ? WHERE hID = ?').run(party_size, hID);
      if (participants !== undefined) {
        db.prepare('DELETE FROM hike_participants WHERE hID = ?').run(hID);
        this.addParticipants(hID, participants);
      }
    },

    listOwnedOpen(uID) {
      return db.prepare(`SELECT * FROM hikes WHERE uID = ? AND returned_at IS NULL
        ORDER BY departure_time, hID`).all(uID).map(hike => ({
          ...hike, ...party(hike.hID), waypoints: waypointsForHike.all(hike.hID),
        }));
    },

    listActive(now) {
      return activeHikes.all(now).map(hike => ({
        ...hike,
        waypoints: waypointsForHike.all(hike.hID),
      }));
    },

    listOverdue(nowMs = Date.now()) {
      return unreturnedHikes.all().filter(hike =>
        isPastExpectedReturn(hike.expected_return, nowMs),
      );
    },

    // Records that the owner is back from hike hID (MH-71), or has cancelled it when it has
    // not started yet (MH-22). returnedAt is 'YYYY-MM-DD HH:MM' in hut time. Returns false,
    // changing nothing, if the hike does not exist, belongs to another user or is already
    // confirmed.
    confirmReturn(hID, uID, returnedAt) {
      return confirmOwnedReturn.run(returnedAt, hID, uID).changes > 0;
    },
  };
}