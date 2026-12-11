import { ConflictError, ValidationError } from '../errors.js';
import { positiveInt } from '../domain/validation.js';
import { transaction } from './transaction.js';

export function createBookingDao(db) {
  // MH-258: every change to a booking records when it was made and by whom (the hiker or the
  // employee). byUID is required: without it the CHECK on updated_by rejects the change.
  const recordUpdate = db.prepare(`UPDATE bookings
    SET updated_at=CURRENT_TIMESTAMP, updated_by=? WHERE bID=?`);
  // Free seats of each table of slot tsID, not counting the seats that booking bID holds.
  const freeSeatsWithout = db.prepare(`
    SELECT st.table_no, st.seats - COALESCE(SUM(bt.seats),0) AS free_seats
    FROM slot_tables st LEFT JOIN booking_tables bt
      ON bt.tsID=st.tsID AND bt.table_no=st.table_no AND bt.bID<>?
    WHERE st.tsID=? GROUP BY st.table_no, st.seats`);

  return {
    atomic: action=>transaction(db,action),
    // A booking cancelled by the staff (MH-15) does not stop the hiker from booking the slot again.
    duplicate: (uID,tsID)=>db.prepare(`SELECT bID FROM bookings
      WHERE uID=? AND tsID=? AND cancelled_at IS NULL`).get(uID,tsID),
    insert({
      tsID,
      uID = null,
      contact_name,
      contact_phone = null,
      n_people,
      created_by = null,
    }) {
      return Number(db.prepare(`INSERT INTO bookings
        (tsID,uID,contact_name,contact_phone,n_people,created_by) VALUES (?,?,?,?,?,?)`)
        .run(tsID,uID,contact_name,contact_phone,n_people,created_by).lastInsertRowid);
    },
    assign(bID,tsID,tables) {
      const q=db.prepare('INSERT INTO booking_tables(bID,tsID,table_no,seats) VALUES (?,?,?,?)');
      for (const t of tables) q.run(bID,tsID,t.table_no,t.seats);
    },
    addRequirements(bID,requirements) {
      const q=db.prepare(`INSERT INTO booking_requirements(bID,n_people,description,allergy) VALUES (?,?,?,?)`);
      for (const r of requirements) q.run(bID,r.n_people,r.description,Number(r.allergy));
    },
    find(bID) {
      const row=db.prepare(`SELECT b.*,s.start_time,s.end_time FROM bookings b
        JOIN timeslots s ON s.tsID=b.tsID WHERE b.bID=?`).get(bID);
      if (!row) return undefined;
      const tables=db.prepare('SELECT table_no,seats FROM booking_tables WHERE bID=? ORDER BY table_no').all(bID);
      const requirements=db.prepare(`SELECT rID,n_people,description,allergy
        FROM booking_requirements WHERE bID=? ORDER BY rID`).all(bID)
        .map(r=>({...r,allergy:Boolean(r.allergy)}));
      // status (MH-253): 'cancelled' once the staff has cancelled the booking, 'active' before.
      const status=row.cancelled_at===null ? 'active' : 'cancelled';
      return {...row,reference:`MH-${row.bID}`,status,tables,requirements};
    },
    listForUser(uID) {
      return db.prepare(`SELECT b.bID FROM bookings b JOIN timeslots s ON s.tsID=b.tsID
        WHERE b.uID=? ORDER BY s.start_time,b.bID`).all(uID).map(r=>this.find(r.bID));
    },
    // MH-15: the bookings shown to the staff, in the same shape as find(), ordered by slot start.
    // date ('YYYY-MM-DD', hut time) keeps the slots starting that day; status ('active' or
    // 'cancelled') keeps the bookings in that state. An omitted filter keeps everything.
    listForStaff({date=null,status=null}={}) {
      return db.prepare(`SELECT b.bID FROM bookings b JOIN timeslots s ON s.tsID=b.tsID
        WHERE (?1 IS NULL OR substr(s.start_time,1,10)=?1)
          AND (?2 IS NULL OR CASE WHEN b.cancelled_at IS NULL THEN 'active' ELSE 'cancelled' END=?2)
        ORDER BY s.start_time,b.bID`).all(date,status).map(r=>this.find(r.bID));
    },

    // MH-133: deletes the booking only if it belongs to uID; returns whether one was deleted.
    // booking_tables and booking_requirements go with it through ON DELETE CASCADE
    // (needs PRAGMA foreign_keys = ON), which frees the assigned seats.
    // A booking already cancelled by the staff is kept, so the hiker still sees it (MH-14).
    cancelOwned: (bID,uID)=>db.prepare(`DELETE FROM bookings
      WHERE bID=? AND uID=? AND cancelled_at IS NULL`).run(bID,uID).changes>0,

    // MH-15: employee byUID cancels booking bID, with an optional reason. The booking is kept
    // with its requirements, so the hiker still sees it as cancelled (MH-14), and its seats are
    // freed. Returns false, changing nothing, if the booking does not exist or is already
    // cancelled. Call it inside atomic(), so that both statements apply together.
    cancel(bID,byUID,reason=null) {
      const cancelled=db.prepare(`UPDATE bookings
        SET cancelled_at=CURRENT_TIMESTAMP, cancelled_by=?, cancel_reason=?
        WHERE bID=? AND cancelled_at IS NULL`).run(byUID,reason,bID).changes>0;
      if (cancelled) this.removeAssignments(bID);
      return cancelled;
    },

    removeAssignments(bID) {
      db.prepare('DELETE FROM booking_tables WHERE bID = ?').run(bID);
    },

    // MH-13: employee byUID seats booking bID at the tables they chose, in place of the current
    // ones. tables is [{table_no, seats}]: each table must belong to the slot of the booking and
    // appear once, and the seats must add up to the party size. Throws ValidationError for a
    // wrong choice and ConflictError when a table has fewer free seats than requested, changing
    // nothing. Returns false if bID is not an active booking. When the slot or the party size
    // change too, call it after update(). Call it inside atomic().
    assignTables(bID, tables, byUID) {
      const booking=db.prepare(`SELECT tsID,n_people FROM bookings
        WHERE bID=? AND cancelled_at IS NULL`).get(bID);
      if (!booking) return false;
      if (!Array.isArray(tables) || tables.length===0) {
        throw new ValidationError('Choose at least one table');
      }
      const free=new Map(freeSeatsWithout.all(bID,booking.tsID).map(t=>[t.table_no,t.free_seats]));
      const chosen=new Set();
      let seats=0;
      for (const t of tables) {
        positiveInt(t.table_no,'table_no');
        positiveInt(t.seats,'seats');
        if (!free.has(t.table_no)) {
          throw new ValidationError(`Table ${t.table_no} is not in the slot of the booking`);
        }
        if (chosen.has(t.table_no)) throw new ValidationError(`Table ${t.table_no} is chosen twice`);
        chosen.add(t.table_no);
        seats+=t.seats;
      }
      if (seats!==booking.n_people) {
        throw new ValidationError(`The seats must add up to the party size (${booking.n_people})`);
      }
      for (const t of tables) {
        if (t.seats>free.get(t.table_no)) {
          throw new ConflictError(`Table ${t.table_no} has only ${free.get(t.table_no)} free seats`);
        }
      }
      recordUpdate.run(byUID,bID);
      this.removeAssignments(bID);
      this.assign(bID,booking.tsID,tables.map(({table_no,seats})=>({table_no,seats})));
      return true;
    },

    // Moves booking bID to slot tsID and/or changes its party size, recording that byUID made
    // the change (MH-258). Remove the assignments first when the slot changes.
    update(bID, { tsID, n_people }, byUID) {
      db.prepare(`
       UPDATE bookings
       SET tsID = ?, n_people = ?, updated_at = CURRENT_TIMESTAMP, updated_by = ?
       WHERE bID = ?
       `).run(tsID, n_people, byUID, bID);
    },

    // Replaces the requirements of booking bID, recording that byUID made the change (MH-258).
    replaceRequirements(bID, requirements, byUID) {
      recordUpdate.run(byUID, bID);
      db.prepare('DELETE FROM booking_requirements WHERE bID = ?').run(bID);

      const insert = db.prepare(`
        INSERT INTO booking_requirements
          (bID, n_people, description, allergy)
           VALUES (?, ?, ?, ?)
           `);

        for (const requirement of requirements) {
          insert.run(
            bID,
            requirement.n_people,
            requirement.description,
            Number(requirement.allergy),
          );
        }    
     },

  };
}