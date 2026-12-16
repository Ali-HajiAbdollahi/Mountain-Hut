import { slotTime } from '../domain/time.js';
import { ConflictError } from '../errors.js';
import { transaction } from './transaction.js';

export function createSlotDao(db) {
  const slot = db.prepare('SELECT * FROM timeslots WHERE tsID = ?');
  const tables = db.prepare(`
    SELECT st.table_no, st.seats,
           st.seats - COALESCE(SUM(bt.seats), 0) AS free_seats
    FROM slot_tables st LEFT JOIN booking_tables bt
      ON bt.tsID = st.tsID AND bt.table_no = st.table_no
    WHERE st.tsID = ? GROUP BY st.table_no, st.seats ORDER BY st.table_no`);
  const insert = db.prepare('INSERT INTO timeslots(start_time,end_time) VALUES (?,?)');
  const insertTable = db.prepare('INSERT INTO slot_tables(tsID,table_no,seats) VALUES (?,?,?)');
  const menuForSlot = db.prepare('SELECT menu FROM slot_menus WHERE tsID = ?');
  const occupancy = db.prepare(`
    SELECT s.tsID, s.start_time, s.end_time,
      COALESCE(c.total_capacity, 0) AS total_capacity,
      COALESCE(b.booked_seats, 0) AS booked_seats,
      COALESCE(c.total_capacity, 0) - COALESCE(b.booked_seats, 0) AS remaining_seats
    FROM timeslots s
    LEFT JOIN (SELECT tsID, SUM(seats) total_capacity FROM slot_tables GROUP BY tsID) c
      ON c.tsID = s.tsID
    LEFT JOIN (SELECT tsID, SUM(seats) booked_seats FROM booking_tables GROUP BY tsID) b
      ON b.tsID = s.tsID
    WHERE s.start_time >= ? AND s.start_time < ?
    ORDER BY s.start_time, s.tsID
  `);
  function changeFutureMenu(id, action) {
    return transaction(db, () => {
      const row = slot.get(id);
      if (!row) return null;
      if (slotTime(row.start_time).toMillis() <= Date.now()) {
        throw new ConflictError('The meal slot has already started');
      }
      return action();
    });
  }

  const dao = {
    occupancyInRange: (from, to) => occupancy.all(from, to),
    atomic: action => transaction(db, action),
    find: id => slot.get(id),
    menu: id => menuForSlot.get(id)?.menu ?? null,
    tables: id => tables.all(id),
    overlaps: (a,b) => db.prepare(
      'SELECT tsID FROM timeslots WHERE start_time < ? AND end_time > ? LIMIT 1').get(b,a),
    list: date => db.prepare(`
      SELECT s.tsID, sm.menu
      FROM timeslots AS s
      LEFT JOIN slot_menus AS sm ON sm.tsID = s.tsID
      WHERE substr(s.start_time, 1, 10) = ?
      ORDER BY s.start_time, s.tsID
    `).all(date),
    // Slots starting in [from, to), e.g. a week; times are 'YYYY-MM-DD HH:MM' strings.
    listRange: (from,to) => db.prepare(`SELECT tsID,start_time,end_time FROM timeslots
      WHERE start_time>=? AND start_time<? ORDER BY start_time,tsID`).all(from,to),
    recentMenus(before) {
      return db.prepare(`
        WITH ranked AS (
          SELECT s.tsID, s.start_time, s.end_time, m.menu,
                 ROW_NUMBER() OVER (
                   PARTITION BY m.menu ORDER BY s.start_time DESC, s.tsID DESC
                 ) AS rank_no
          FROM slot_menus m JOIN timeslots s ON s.tsID = m.tsID
          WHERE s.start_time < ?
        )
        SELECT tsID, start_time, end_time, menu FROM ranked WHERE rank_no = 1
        ORDER BY start_time DESC, tsID DESC LIMIT 20
      `).all(before);
    },
    deleteSlotMenu(tsID) {
      return changeFutureMenu(tsID, () => {
        db.prepare('DELETE FROM slot_menus WHERE tsID = ?').run(tsID);
        return true;
      });
    },
    saveSlotMenu(tsID, menu) {
      return changeFutureMenu(tsID, () => db.prepare(`
        INSERT INTO slot_menus (tsID, menu)
        SELECT tsID, ? FROM timeslots WHERE tsID = ?
        ON CONFLICT(tsID) DO UPDATE SET menu = excluded.menu
        RETURNING tsID, menu
      `).get(menu, tsID) ?? null);
    },
    insert(a,b) { return Number(insert.run(a,b).lastInsertRowid); },
    insertTables(id, rows) {
      for (const t of rows) insertTable.run(id,t.table_no,t.seats);
    },

    // Only active bookings stop a week from being replaced: the ones cancelled by the staff
    // (MH-15) are removed together with their slots by deleteWeek.
    targetHasBookings(from, to) {
      return Boolean(db.prepare(`
        SELECT 1 FROM bookings b JOIN timeslots s ON s.tsID = b.tsID
        WHERE s.start_time >= ? AND s.start_time < ? AND b.cancelled_at IS NULL LIMIT 1
      `).get(from, to));
    },
    // Call it only once targetHasBookings has returned false. bookings.tsID has no ON DELETE
    // CASCADE, so the cancelled bookings of the week are deleted first (their requirements
    // go with them); they no longer hold any table.
    deleteWeek(from, to) {
      // Weekly replacement must not erase a menu whose service has started.
      const first = db.prepare(`
        SELECT MIN(s.start_time) AS start_time FROM timeslots s
        JOIN slot_menus m ON m.tsID = s.tsID
        WHERE s.start_time >= ? AND s.start_time < ?
      `).get(from, to);
      if (first.start_time && slotTime(first.start_time).toMillis() <= Date.now()) {
        throw new ConflictError('Cannot replace a week with a started menu');
      }
      db.prepare(`
        DELETE FROM bookings WHERE cancelled_at IS NOT NULL AND tsID IN
          (SELECT tsID FROM timeslots WHERE start_time >= ? AND start_time < ?)
      `).run(from, to);
      return Number(db.prepare(
        'DELETE FROM timeslots WHERE start_time >= ? AND start_time < ?'
      ).run(from, to).changes);
    },
    // The service owns the transaction covering source reads and replacement.
    copyWeek(copies) {
      return copies.map(({ sourceTsID, start_time, end_time }) => {
        if (dao.overlaps(start_time, end_time)) throw new ConflictError('Slot overlaps an existing slot');
        const id = dao.insert(start_time, end_time);
        dao.insertTables(id, dao.tables(sourceTsID).map(({ table_no, seats }) => ({ table_no, seats })));
        return id;
      });
    },
  };
  return dao;
}