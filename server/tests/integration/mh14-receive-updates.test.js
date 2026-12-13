// MH-14 Receive updates — integration tests (booking DAO and seed on the real schema)
import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { openDb } from '../../db.js';
import { createBookingDao } from '../../dao/bookingDao.js';

const schema = readFileSync(new URL('../../../database/schema.sql', import.meta.url), 'utf8');
const seed = readFileSync(new URL('../../../database/seed.sql', import.meta.url), 'utf8');

let db;
let dao;

beforeEach(() => {
  db = openDb(':memory:');
  db.exec(schema);
  db.exec(seed);
  dao = createBookingDao(db);
});

afterEach(() => {
  db?.close();
});

describe('What the hiker sees of a booking changed or cancelled by the staff', () => {
  it('an active booking has status "active" and no cancellation', () => {
    expect(dao.find(1)).toMatchObject({
      status: 'active', cancelled_at: null, cancelled_by: null, cancel_reason: null,
    });
  });

  it('a cancelled booking keeps its details, status "cancelled" and the reason', () => {
    expect(dao.find(6)).toMatchObject({
      bID: 6,
      reference: 'MH-6',
      uID: 2,
      n_people: 3,
      start_time: '2026-11-02 12:00',
      status: 'cancelled',
      cancelled_by: 1,
      cancel_reason: 'Requested by phone: the group changed its route',
      tables: [],
      requirements: [expect.objectContaining({ n_people: 1, description: 'Nut allergy', allergy: true })],
    });
  });

  it('the hiker\'s list includes the cancelled bookings, in order of meal time', () => {
    const list = dao.listForUser(2);
    expect(list.map(b => [b.bID, b.status])).toEqual([[1, 'active'], [5, 'active'], [6, 'cancelled']]);
  });

  it('a booking cancelled by the staff stays in the list of the hiker', () => {
    dao.atomic(() => dao.cancel(2, 1, 'Kitchen closed'));
    expect(dao.listForUser(3)).toEqual([expect.objectContaining({ bID: 2, status: 'cancelled' })]);
  });

  it('the hiker cannot delete a booking already cancelled by the staff', () => {
    expect(dao.cancelOwned(6, 2)).toBe(false);
    expect(dao.find(6)).toMatchObject({ status: 'cancelled' });
  });

  it('the hiker can still delete an active booking', () => {
    expect(dao.cancelOwned(5, 2)).toBe(true);
    expect(dao.find(5)).toBeUndefined();
  });
});

describe('MH-261 seed with modified and cancelled bookings', () => {
  it('booking 4 was entered and then changed by an employee', () => {
    expect(dao.find(4)).toMatchObject({
      uID: 4,
      created_by: 1,
      created_at: '2026-10-22 09:30:00',
      updated_at: '2026-10-29 16:45:00',
      updated_by: 1,
      status: 'active',
      tables: [{ table_no: 3, seats: 4 }],
    });
  });

  it('booking 6 was cancelled by an employee and holds no table', () => {
    expect(dao.find(6)).toMatchObject({
      created_at: '2026-10-20 18:10:00',
      cancelled_at: '2026-10-30 08:20:00',
      updated_at: null,
    });
    const taken = db.prepare('SELECT COUNT(*) AS n FROM booking_tables WHERE tsID = 4').get();
    expect(taken.n).toBe(0);
  });

  it('the other seed bookings are active and never changed', () => {
    for (const bID of [1, 2, 3, 5]) {
      expect(dao.find(bID)).toMatchObject({ status: 'active', updated_at: null, cancelled_at: null });
    }
  });
});
