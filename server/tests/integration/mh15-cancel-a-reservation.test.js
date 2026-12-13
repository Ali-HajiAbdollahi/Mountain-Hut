// MH-15 Cancel a reservation — integration tests (booking and slot DAOs on the real schema and seed)
import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { openDb } from '../../db.js';
import { createBookingDao } from '../../dao/bookingDao.js';
import { createSlotDao } from '../../dao/slotDao.js';
import { createBookingChangeService } from '../../services/bookingChangeService.js';
import { ConflictError } from '../../errors.js';

const schema = readFileSync(new URL('../../../database/schema.sql', import.meta.url), 'utf8');
const seed = readFileSync(new URL('../../../database/seed.sql', import.meta.url), 'utf8');
const TIMESTAMP = /^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$/;
const EMPLOYEE = 1;

let db;
let dao;
let slots;

beforeEach(() => {
  db = openDb(':memory:');
  db.exec(schema);
  db.exec(seed);
  dao = createBookingDao(db);
  slots = createSlotDao(db);
});

afterEach(() => {
  db?.close();
});

const ids = list => list.map(b => b.bID);

describe('MH-254 cancel a booking', () => {
  it('keeps the booking as cancelled, with who, when and why', () => {
    expect(dao.atomic(() => dao.cancel(1, EMPLOYEE, 'Group did not arrive'))).toBe(true);
    const booking = dao.find(1);
    expect(booking).toMatchObject({
      status: 'cancelled', cancelled_by: EMPLOYEE, cancel_reason: 'Group did not arrive',
    });
    expect(booking.cancelled_at).toMatch(TIMESTAMP);
  });

  it('keeps the requirements but frees the tables', () => {
    dao.atomic(() => dao.cancel(1, EMPLOYEE));
    expect(dao.find(1).tables).toEqual([]);
    expect(dao.find(1).requirements).toEqual([expect.objectContaining({ description: 'Vegetarian' })]);

    const bID = dao.insert({ tsID: 1, uID: 3, contact_name: 'Sara Verdi', n_people: 8 });
    expect(dao.assignTables(bID, [{ table_no: 4, seats: 6 }, { table_no: 1, seats: 2 }], EMPLOYEE))
      .toBe(true);
  });

  it('a reason is optional', () => {
    dao.atomic(() => dao.cancel(2, EMPLOYEE));
    expect(dao.find(2)).toMatchObject({ status: 'cancelled', cancel_reason: null });
  });

  it('returns false and changes nothing for a booking already cancelled', () => {
    const before = dao.find(6);
    expect(dao.atomic(() => dao.cancel(6, EMPLOYEE, 'Again'))).toBe(false);
    expect(dao.find(6)).toEqual(before);
  });

  it('returns false for an unknown booking', () => {
    expect(dao.atomic(() => dao.cancel(999, EMPLOYEE))).toBe(false);
  });

  it('a blank reason is refused and the booking stays active with its tables', () => {
    const before = dao.find(1);
    expect(() => dao.atomic(() => dao.cancel(1, EMPLOYEE, '   '))).toThrow();
    expect(dao.find(1)).toEqual(before);
  });
});

describe('MH-256 list bookings for staff', () => {
  it('without filters lists every booking, by meal time, in the shape of find()', () => {
    const list = dao.listForStaff();
    expect(ids(list)).toEqual([1, 2, 3, 4, 5, 6]);
    expect(list[5]).toEqual(dao.find(6));
  });

  it('filters by the day of the meal', () => {
    expect(ids(dao.listForStaff({ date: '2026-11-01' }))).toEqual([1, 2, 3, 4, 5]);
    expect(ids(dao.listForStaff({ date: '2026-11-02' }))).toEqual([6]);
    expect(dao.listForStaff({ date: '2026-11-03' })).toEqual([]);
  });

  it('filters by status', () => {
    expect(ids(dao.listForStaff({ status: 'active' }))).toEqual([1, 2, 3, 4, 5]);
    expect(ids(dao.listForStaff({ status: 'cancelled' }))).toEqual([6]);
  });

  it('combines the two filters', () => {
    expect(dao.listForStaff({ date: '2026-11-02', status: 'active' })).toEqual([]);
    dao.atomic(() => dao.cancel(3, EMPLOYEE));
    expect(ids(dao.listForStaff({ date: '2026-11-01', status: 'cancelled' }))).toEqual([3]);
  });
});

describe('MH-255 cancelled bookings in the existing queries', () => {
  it('a cancelled booking does not stop the hiker from booking the slot again', () => {
    expect(dao.duplicate(2, 4)).toBeUndefined();
    expect(dao.duplicate(2, 1)).toEqual({ bID: 1 });
  });

  it('a week with only cancelled bookings can be replaced', () => {
    expect(slots.targetHasBookings('2026-11-02 00:00', '2026-11-03 00:00')).toBe(false);
    expect(slots.targetHasBookings('2026-11-01 00:00', '2026-11-02 00:00')).toBe(true);
  });

  it('replacing the week deletes the cancelled bookings with their requirements', () => {
    expect(slots.deleteWeek('2026-11-02 00:00', '2026-11-03 00:00')).toBe(1);
    expect(dao.find(6)).toBeUndefined();
    expect(db.prepare('SELECT COUNT(*) AS n FROM booking_requirements WHERE bID = 6').get().n).toBe(0);
    expect(dao.find(1)).toMatchObject({ status: 'active' });
  });

  it('the hiker cannot change a booking cancelled by the staff', () => {
    const service = createBookingChangeService(dao, slots);
    expect(() => service.update(6, { n_people: 2 }, { uID: 2, role: 'hiker' })).toThrow(ConflictError);
    expect(() => service.update(6, { n_people: 2 }, { uID: 2, role: 'hiker' }))
      .toThrow('A cancelled booking cannot be changed');
    expect(dao.find(6).n_people).toBe(3);
  });
});

describe('MH-253 booking status in the database', () => {
  it('refuses a cancellation without its author, and the opposite', () => {
    expect(() => db.prepare('UPDATE bookings SET cancelled_by = 1 WHERE bID = 1').run()).toThrow();
    expect(() => db.prepare('UPDATE bookings SET cancelled_at = CURRENT_TIMESTAMP WHERE bID = 1').run())
      .toThrow();
  });

  it('refuses a reason on an active booking', () => {
    expect(() => db.prepare("UPDATE bookings SET cancel_reason = 'x' WHERE bID = 1").run()).toThrow();
  });
});
