// MH-13 Change a reservation — integration tests (booking DAO on the real schema and seed, HTTP API)
import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { addEmployee, addHiker, addSlot, createTestContext, freezeTime, loginAs, seatsOf } from '../helpers/app.js';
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

describe('PATCH /api/staff/bookings/:id', () => {
  let ctx, marco, employee, warden, staff, lunch, dinner, bID;

  const book = async (hiker, tsID = lunch, n_people = 4) => (await staff.post('/api/staff/bookings').send({
    hiker, tsID, n_people, requirements: [{ description: 'Vegan', allergy: false, n_people: 1 }],
  })).body.booking.bID;
  const change = (body, id = bID, agent = staff) => agent.patch(`/api/staff/bookings/${id}`).send(body);

  beforeEach(async () => {
    freezeTime();
    ctx = createTestContext();
    marco = addHiker(ctx);
    employee = addEmployee(ctx);
    warden = addEmployee(ctx, { name: 'Walter Rossi', email: 'walter@hut.it' });
    ctx.db.prepare("UPDATE users SET role = 'warden' WHERE uID = ?").run(warden.uID);
    lunch = addSlot(ctx, '2026-12-05 12:00', '2026-12-05 13:00', { 1: 4, 2: 6 });
    dinner = addSlot(ctx, '2026-12-05 19:00', '2026-12-05 20:30', { 1: 4, 2: 4 });
    staff = await loginAs(ctx, 'elena@hut.it');
    bID = await book({ mode: 'existing', uID: marco.uID });
    ctx.mail.sent.length = 0;
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  it('the employee changes size, requirements and tables, and the hiker is emailed', async () => {
    const res = await change({
      n_people: 6,
      requirements: [{ description: 'Peanuts', allergy: true, n_people: 1 }],
      tables: [{ table_no: 2, seats: 6 }],
    });
    expect(res.status).toBe(200);
    expect(res.body.booking).toMatchObject({
      bID, tsID: lunch, n_people: 6, status: 'active', updated_by: employee.uID,
      tables: [{ table_no: 2, seats: 6 }],
      requirements: [expect.objectContaining({ description: 'Peanuts', allergy: true, n_people: 1 })],
    });
    expect(res.body.notification).toMatchObject({ status: 'accepted' });
    expect(seatsOf(ctx, bID)).toEqual({ 2: 6 });
    expect(ctx.mail.sent).toEqual([expect.objectContaining({
      to: 'marco@mail.it', subject: `Mountain Hut: Your Booking has been Updated (Ref: MH-${bID})`,
    })]);
    expect(ctx.mail.sent[0].text).toContain('Party size: 6');
  });

  it('the warden can change a reservation too', async () => {
    const wardenAgent = await loginAs(ctx, 'walter@hut.it');
    const res = await change({ n_people: 2 }, bID, wardenAgent);
    expect(res.status).toBe(200);
    expect(res.body.booking).toMatchObject({ n_people: 2, updated_by: warden.uID });
  });

  it('moves the party to another meal and seats it automatically', async () => {
    const res = await change({ tsID: dinner });
    expect(res.status).toBe(200);
    expect(res.body.booking).toMatchObject({ tsID: dinner, start_time: '2026-12-05 19:00', n_people: 4 });
    expect(seatsOf(ctx, bID)).toEqual({ 1: 4 });
    const atLunch = ctx.db.prepare('SELECT COUNT(*) AS n FROM booking_tables WHERE tsID = ?').get(lunch);
    expect(atLunch.n).toBe(0);
  });

  it('keeps the tables when only the requirements change', async () => {
    const before = seatsOf(ctx, bID);
    const res = await change({ requirements: [] });
    expect(res.status).toBe(200);
    expect(res.body.booking.requirements).toEqual([]);
    expect(seatsOf(ctx, bID)).toEqual(before);
  });

  it('tables: null seats the party again automatically', async () => {
    await change({ tables: [{ table_no: 2, seats: 4 }] });
    expect((await change({ tables: null })).status).toBe(200);
    expect(seatsOf(ctx, bID)).toEqual({ 1: 4 });
  });

  it('the hiker sees the new details and who changed them', async () => {
    await change({ n_people: 3 });
    const res = await (await loginAs(ctx, 'marco@mail.it')).get(`/api/bookings/${bID}`);
    expect(res.body).toMatchObject({ n_people: 3, updated_by: employee.uID });
  });

  it('the change is kept even if the email cannot be sent', async () => {
    ctx.mail.send = async () => { throw new Error('SMTP down'); };
    const res = await change({ n_people: 3 });
    expect(res.status).toBe(200);
    expect(res.body.notification).toEqual({ status: 'failed' });
    expect(res.body.booking.n_people).toBe(3);
  });

  it.each([
    ['an empty change', {}],
    ['seats that do not match the party', { tables: [{ table_no: 2, seats: 3 }] }],
  ])('rejects %s with 400', async (_, body) => {
    expect((await change(body)).status).toBe(400);
  });

  it('rejects an invalid id with 400 and unknown reservations or slots with 404', async () => {
    expect((await staff.patch('/api/staff/bookings/abc').send({ n_people: 2 })).status).toBe(400);
    expect((await change({ n_people: 2 }, 999)).status).toBe(404);
    expect((await change({ tsID: 999 })).status).toBe(404);
  });

  it('refuses a party that does not fit, keeping the original reservation', async () => {
    const before = (await staff.get('/api/staff/bookings')).body[0];
    const res = await change({ n_people: 11, requirements: [] });
    expect(res.status).toBe(409);
    expect(res.body.error.message).toBe('Not enough free seats');
    expect((await staff.get('/api/staff/bookings')).body[0]).toEqual(before);
  });

  it('refuses to move the hiker to a meal they have already booked', async () => {
    await book({ mode: 'existing', uID: marco.uID }, dinner, 2);
    const res = await change({ tsID: dinner });
    expect(res.status).toBe(409);
    expect(res.body.error.message).toBe('Hiker already booked this slot');
  });

  it('refuses a change to a meal that has started, or a move to one', async () => {
    const past = addSlot(ctx, '2026-11-30 12:00', '2026-11-30 13:00', { 1: 4 });
    const old = Number(ctx.db.prepare(`INSERT INTO bookings (tsID, uID, contact_name, n_people)
      VALUES (?, ?, 'Marco Bianchi', 2)`).run(past, marco.uID).lastInsertRowid);
    expect((await change({ n_people: 3 }, old)).status).toBe(409);
    expect((await change({ tsID: past })).status).toBe(409);
  });
});
