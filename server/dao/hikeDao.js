import { transaction } from './transaction.js';

export function createHikeDao(db) {
  const insertHike = db.prepare(`
    INSERT INTO hikes
      (uID, destination, route, departure_time, expected_return)
    VALUES (?, ?, ?, ?, ?)
  `);
  const insertWaypoint = db.prepare(`
    INSERT INTO hike_waypoints (hID, position, name)
    VALUES (?, ?, ?)
  `);
  const insertPartyMember = db.prepare(`
    INSERT INTO hike_party_members (hID, position, name, phone)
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
  const waypointsForHike = db.prepare(`
    SELECT position, name
    FROM hike_waypoints
    WHERE hID = ?
    ORDER BY position
  `);
  const partyOfHike = db.prepare(`
    SELECT position, name, phone
    FROM hike_party_members
    WHERE hID = ?
    ORDER BY position
  `);
  // A single UPDATE, so the first confirmation is never overwritten. The departure
  // condition keeps the CHECK (returned_at >= departure_time) from failing.
  const confirmOwnedReturn = db.prepare(`
    UPDATE hikes
    SET returned_at = ?
    WHERE hID = ?
      AND uID = ?
      AND returned_at IS NULL
      AND departure_time <= ?
  `);

  return {
    atomic: action => transaction(db, action),

    insert({ uID, destination, route, departure_time, expected_return }) {
      return Number(insertHike.run(
        uID,
        destination,
        route,
        departure_time,
        expected_return,
      ).lastInsertRowid);
    },

    addWaypoints(hID, waypoints) {
      waypoints.forEach((waypoint, index) => {
        insertWaypoint.run(hID, index + 1, waypoint.name);
      });
    },

    // Saves the party of hike hID (MH-72) in the order given: the first member is the hiker
    // who registers the hike. A missing phone is stored as NULL. Call it inside atomic(),
    // together with insert(), so that an invalid member also cancels the hike.
    addPartyMembers(hID, members) {
      members.forEach((member, index) => {
        insertPartyMember.run(hID, index + 1, member.name, member.phone ?? null);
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

      return { ...hike, waypoints, party_members: partyOfHike.all(hID) };
    },

    // The party of hike hID (MH-72) in order, the hiker who registered it first; the party
    // size is the length of the list. Empty for an unknown hike.
    partyMembers(hID) {
      return partyOfHike.all(hID);
    },

    listOwnedOpen(uID) {
      return db.prepare(`SELECT * FROM hikes WHERE uID = ? AND returned_at IS NULL
        ORDER BY departure_time, hID`).all(uID).map(hike => ({
          ...hike, waypoints: waypointsForHike.all(hike.hID),
        }));
    },

    confirmReturn(hID, uID, returnedAt) {
      return db.prepare(`UPDATE hikes SET returned_at = ?
        WHERE hID = ? AND uID = ? AND returned_at IS NULL
        RETURNING *`).get(returnedAt, hID, uID);
    },

    listOwnedOpen(uID) {
      return db.prepare(`SELECT * FROM hikes WHERE uID = ? AND returned_at IS NULL
        ORDER BY departure_time, hID`).all(uID).map(hike => ({
          ...hike, waypoints: waypointsForHike.all(hike.hID),
        }));
    },

    createWithParty(hike, waypoints, participants) {
      return transaction(db, () => {
        const hID = this.insert(hike);
        this.addWaypoints(hID, waypoints);
        this.addParticipants(hID, participants);
        return this.find(hID);
      });
    },

    addParticipants(hID, people) {
      const insert = db.prepare('INSERT INTO hike_participants (hID, position, name) VALUES (?, ?, ?)');
      people.forEach((person, index) => insert.run(hID, index + 1, person.name));
    },

    confirmReturn(hID, uID, returnedAt) {
      return db.prepare(`UPDATE hikes SET returned_at = ?
        WHERE hID = ? AND uID = ? AND returned_at IS NULL
        RETURNING *`).get(returnedAt, hID, uID);
    },

    listOwnedOpen(uID) {
      return db.prepare(`SELECT * FROM hikes WHERE uID = ? AND returned_at IS NULL
        ORDER BY departure_time, hID`).all(uID).map(hike => ({
          ...hike, waypoints: waypointsForHike.all(hike.hID),
        }));
    },

    listActive(now) {
      return activeHikes.all(now).map(hike => ({
        ...hike,
        waypoints: waypointsForHike.all(hike.hID),
      }));
    },

    // Records that the owner is back from hike hID (MH-71). returnedAt is 'YYYY-MM-DD HH:MM'
    // in hut time. Returns false, changing nothing, if the hike does not exist, belongs to
    // another user, is already confirmed or has not started yet at returnedAt.
    confirmReturn(hID, uID, returnedAt) {
      return confirmOwnedReturn.run(returnedAt, hID, uID, returnedAt).changes > 0;
    },
  };
}
import { transaction } from './transaction.js';

export function createHikeDao(db) {
  const insertHike = db.prepare(`
    INSERT INTO hikes
      (uID, destination, route, departure_time, expected_return)
    VALUES (?, ?, ?, ?, ?)
  `);
  const insertWaypoint = db.prepare(`
    INSERT INTO hike_waypoints (hID, position, name)
    VALUES (?, ?, ?)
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
  const waypointsForHike = db.prepare(`
    SELECT position, name
    FROM hike_waypoints
    WHERE hID = ?
    ORDER BY position
  `);

  function party(hID) {
    const participants = db.prepare(`SELECT position, name FROM hike_participants
      WHERE hID = ? ORDER BY position`).all(hID);
    return { participants, party_size: participants.length || null };
  }

  return {
    atomic: action => transaction(db, action),

    insert({ uID, destination, route, departure_time, expected_return }) {
      return Number(insertHike.run(
        uID,
        destination,
        route,
        departure_time,
        expected_return,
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

    createWithParty(hike, waypoints, participants) {
      return transaction(db, () => {
        const hID = this.insert(hike);
        this.addWaypoints(hID, waypoints);
        this.addParticipants(hID, participants);
        return this.find(hID);
      });
    },

    readParty: party,

    addParticipants(hID, people) {
      const insert = db.prepare('INSERT INTO hike_participants (hID, position, name) VALUES (?, ?, ?)');
      people.forEach((person, index) => insert.run(hID, index + 1, person.name));
    },

    confirmReturn(hID, uID, returnedAt) {
      return db.prepare(`UPDATE hikes SET returned_at = ?
        WHERE hID = ? AND uID = ? AND returned_at IS NULL
        RETURNING *`).get(returnedAt, hID, uID);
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
  };
}