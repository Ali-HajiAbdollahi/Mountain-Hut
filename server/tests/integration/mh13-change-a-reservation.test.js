// MH-13 Change a reservation — integration tests (booking DAO on the real schema and seed)
import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { openDb } from '../../db.js';
import { createBookingDao } from '../../dao/bookingDao.js';
import { ConflictError, ValidationError } from '../../errors.js';

const schema = readFileSync(new URL('../../../database/schema.sql', import.meta.url), 'utf8');
const seed = readFileSync(new URL('../../../database/seed.sql', import.meta.url), 'utf8');
const TIMESTAMP = /^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$/;
const EMPLOYEE = 1;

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

describe('MH-257 assign tables manually', () => {
  it('seats the booking at the chosen tables in place of the current ones', () => {
    expect(dao.assignTables(4, [{ table_no: 2, seats: 2 }, { table_no: 1, seats: 2 }], EMPLOYEE)).toBe(true);
    expect(dao.find(4).tables).toEqual([{ table_no: 1, seats: 2 }, { table_no: 2, seats: 2 }]);
  });

  it('counts the seats the booking already holds as free', () => {
    expect(dao.assignTables(4, [{ table_no: 3, seats: 4 }], EMPLOYEE)).toBe(true);
    expect(dao.find(4).tables).toEqual([{ table_no: 3, seats: 4 }]);
  });

  it('frees the old tables for the other bookings of the slot', () => {
    dao.assignTables(4, [{ table_no: 4, seats: 4 }], EMPLOYEE);
    const bID = dao.insert({ tsID: 2, uID: 3, contact_name: 'Sara Verdi', n_people: 4 });
    expect(dao.assignTables(bID, [{ table_no: 3, seats: 4 }], EMPLOYEE)).toBe(true);
    expect(dao.find(bID).tables).toEqual([{ table_no: 3, seats: 4 }]);
  });

  it('ignores the extra fields of a chosen table', () => {
    dao.assignTables(4, [{ table_no: 4, seats: 4, label: 'window' }], EMPLOYEE);
    expect(dao.find(4).tables).toEqual([{ table_no: 4, seats: 4 }]);
  });

  it('refuses a table without enough free seats and changes nothing', () => {
    const before = dao.find(2);
    expect(() => dao.assignTables(2, [{ table_no: 4, seats: 3 }], EMPLOYEE)).toThrow(ConflictError);
    expect(() => dao.assignTables(2, [{ table_no: 4, seats: 3 }], EMPLOYEE))
      .toThrow('Table 4 has only 0 free seats');
    expect(dao.find(2)).toEqual(before);
  });

  it.each([
    ['no tables', [], 'Choose at least one table'],
    ['not a list', { table_no: 1, seats: 4 }, 'Choose at least one table'],
    ['a table of another slot', [{ table_no: 9, seats: 4 }], 'Table 9 is not in the slot of the booking'],
    ['the same table twice', [{ table_no: 1, seats: 2 }, { table_no: 1, seats: 2 }], 'Table 1 is chosen twice'],
    ['fewer seats than the party', [{ table_no: 4, seats: 3 }], 'The seats must add up to the party size (4)'],
    ['more seats than the party', [{ table_no: 4, seats: 5 }], 'The seats must add up to the party size (4)'],
    ['an invalid table number', [{ table_no: 0, seats: 4 }], 'table_no must be a positive integer'],
    ['seats that are not a number', [{ table_no: 4, seats: '4' }], 'seats must be a positive integer'],
  ])('rejects %s and changes nothing', (_, tables, message) => {
    const before = dao.find(4);
    expect(() => dao.assignTables(4, tables, EMPLOYEE)).toThrow(ValidationError);
    expect(() => dao.assignTables(4, tables, EMPLOYEE)).toThrow(message);
    expect(dao.find(4)).toEqual(before);
  });

  it('returns false for an unknown or cancelled booking', () => {
    expect(dao.assignTables(999, [{ table_no: 1, seats: 2 }], EMPLOYEE)).toBe(false);
    expect(dao.assignTables(6, [{ table_no: 2, seats: 3 }], EMPLOYEE)).toBe(false);
    expect(dao.find(6).tables).toEqual([]);
  });

  it('seats a booking moved to another slot with a new party size', () => {
    dao.atomic(() => {
      dao.removeAssignments(2);
      dao.update(2, { tsID: 5, n_people: 6 }, EMPLOYEE);
      dao.assignTables(2, [{ table_no: 3, seats: 4 }, { table_no: 1, seats: 2 }], EMPLOYEE);
    });
    expect(dao.find(2)).toMatchObject({
      tsID: 5, n_people: 6, tables: [{ table_no: 1, seats: 2 }, { table_no: 3, seats: 4 }],
    });
  });
});

describe('MH-258 record the last update', () => {
  it('a new booking has not been changed yet', () => {
    const bID = dao.insert({ tsID: 5, uID: 3, contact_name: 'Sara Verdi', n_people: 2 });
    expect(dao.find(bID)).toMatchObject({ updated_at: null, updated_by: null });
  });

  it('assigning tables records when and by whom', () => {
    dao.assignTables(2, [{ table_no: 3, seats: 3 }], EMPLOYEE);
    const booking = dao.find(2);
    expect(booking.updated_by).toBe(EMPLOYEE);
    expect(booking.updated_at).toMatch(TIMESTAMP);
  });

  it('changing the slot or the party size records who made the change', () => {
    dao.update(2, { tsID: 1, n_people: 2 }, 3);
    expect(dao.find(2)).toMatchObject({ n_people: 2, updated_by: 3 });
    expect(dao.find(2).updated_at).toMatch(TIMESTAMP);

    dao.update(4, { tsID: 2, n_people: 4 }, EMPLOYEE);
    expect(dao.find(4).updated_at).not.toBe('2026-10-29 16:45:00');
  });

  it('replacing the requirements records who made the change', () => {
    dao.replaceRequirements(1, [{ n_people: 1, description: 'Vegan', allergy: false }], 2);
    const booking = dao.find(1);
    expect(booking.requirements).toEqual([
      expect.objectContaining({ n_people: 1, description: 'Vegan', allergy: false }),
    ]);
    expect(booking).toMatchObject({ updated_by: 2 });
    expect(booking.updated_at).toMatch(TIMESTAMP);
  });

  it('a failed assignment does not record an update', () => {
    expect(() => dao.assignTables(2, [{ table_no: 4, seats: 3 }], EMPLOYEE)).toThrow(ConflictError);
    expect(dao.find(2)).toMatchObject({ updated_at: null, updated_by: null });
  });

  it('the database refuses an update time without its author, and the opposite', () => {
    expect(() => db.prepare('UPDATE bookings SET updated_by = 1 WHERE bID = 1').run()).toThrow();
    expect(() => db.prepare('UPDATE bookings SET updated_at = CURRENT_TIMESTAMP WHERE bID = 1').run())
      .toThrow();
  });
});
