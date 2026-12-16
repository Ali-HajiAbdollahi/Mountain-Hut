// MH-14 Receive updates — integration tests (booking DAO and seed on the real schema, HTTP API)
import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { addEmployee, addHiker, addSlot, createTestContext, freezeTime, loginAs } from '../helpers/app.js';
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

describe('Emails to the hiker after a staff change (HTTP API)', () => {
  let ctx, marco, warden, staff, wardenAgent, lunch, dinner, bID;

  const book = async (hiker, n_people = 4) => (await staff.post('/api/staff/bookings').send({
    hiker, tsID: lunch, n_people, requirements: [{ description: 'Vegan', allergy: false, n_people: 1 }],
  })).body.booking.bID;
  const change = (body, id = bID) => staff.patch(`/api/staff/bookings/${id}`).send(body);
  const cancel = (body = {}, id = bID) => wardenAgent.post(`/api/staff/bookings/${id}/cancel`).send(body);

  beforeEach(async () => {
    freezeTime();
    ctx = createTestContext();
    marco = addHiker(ctx);
    addEmployee(ctx);
    warden = addEmployee(ctx, { name: 'Walter Rossi', email: 'walter@hut.it' });
    ctx.db.prepare("UPDATE users SET role = 'warden' WHERE uID = ?").run(warden.uID);
    lunch = addSlot(ctx, '2026-12-05 12:00', '2026-12-05 13:00', { 1: 4, 2: 6 });
    dinner = addSlot(ctx, '2026-12-05 19:00', '2026-12-05 20:30', { 1: 4, 2: 4 });
    staff = await loginAs(ctx, 'elena@hut.it');
    wardenAgent = await loginAs(ctx, 'walter@hut.it');
    bID = await book({ mode: 'existing', uID: marco.uID });
    ctx.mail.sent.length = 0;
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  it('a move to another meal is emailed with the previous and the new meal', async () => {
    const res = await change({ tsID: dinner });
    expect(res.body.notification).toMatchObject({ status: 'accepted' });
    expect(ctx.mail.sent).toEqual([expect.objectContaining({
      to: 'marco@mail.it', subject: `Mountain Hut: Your Booking has been Updated (Ref: MH-${bID})`,
    })]);
    const { text } = ctx.mail.sent[0];
    expect(text).toContain('The hut staff updated your reservation.');
    expect(text).toContain('Previous meal: 2026-12-05 12:00 - 13:00 (Europe/Rome)');
    expect(text).toContain('New meal: 2026-12-05 19:00 - 20:30 (Europe/Rome)');
    expect(text).toContain('Your current booking details:');
    expect(text).toContain('Time slot: 19:00 - 20:30 (Europe/Rome)');
  });

  it('the hiker sees the new details of the reservation', async () => {
    await change({ tsID: dinner });
    const res = await (await loginAs(ctx, 'marco@mail.it')).get(`/api/bookings/${bID}`);
    expect(res.body).toMatchObject({ bID, tsID: dinner, start_time: '2026-12-05 19:00', status: 'active' });
  });

  it('lists the removed and the added requirements', async () => {
    await change({ requirements: [{ description: 'Peanuts', allergy: true, n_people: 1 }] });
    const { text } = ctx.mail.sent[0];
    expect(text).toContain('Removed requirement: People: 1: Vegan');
    expect(text).toContain('Added requirement: ALLERGY — People: 1: Peanuts');
    expect(text).not.toContain('Previous meal');
  });

  it('shows the new party size together with the previous and the new tables', async () => {
    await change({ n_people: 6, tables: [{ table_no: 2, seats: 6 }] });
    const { text } = ctx.mail.sent[0];
    expect(text).toContain('Party size changed from 4 to 6.');
    expect(text).toContain('Previous tables: Table 1 (4 seats)');
    expect(text).toContain('New tables: Table 2 (6 seats)');
    expect(text).toContain('Party size: 6');
  });

  it('a change that leaves the reservation as it was sends no email', async () => {
    const res = await change({ n_people: 4 });
    expect(res.status).toBe(200);
    expect(res.body.notification).toEqual({ status: 'skipped', reason: 'no_changes' });
    expect(ctx.mail.sent).toEqual([]);
  });

  it('a party booked without an email address is not notified', async () => {
    const temporary = await book({ mode: 'temporary', name: 'Rossi Group' }, 2);
    ctx.mail.sent.length = 0;
    const res = await change({ n_people: 3 }, temporary);
    expect(res.status).toBe(200);
    expect(res.body.notification).toEqual({ status: 'skipped' });
    expect(ctx.mail.sent).toEqual([]);
  });

  it('a rejected change sends no email', async () => {
    expect((await change({ tables: [{ table_no: 2, seats: 3 }] })).status).toBe(400);
    expect((await change({ n_people: 11, requirements: [] })).status).toBe(409);
    expect(ctx.mail.sent).toEqual([]);
  });

  it('the hiker sees a reservation cancelled by the warden', async () => {
    await cancel({ reason: 'Kitchen closed' });
    const marcoAgent = await loginAs(ctx, 'marco@mail.it');
    expect((await marcoAgent.get(`/api/bookings/${bID}`)).body).toMatchObject({
      bID, status: 'cancelled', cancelled_by: warden.uID, cancel_reason: 'Kitchen closed',
    });
    expect((await marcoAgent.get('/api/bookings')).body).toEqual([
      expect.objectContaining({ bID, status: 'cancelled' }),
    ]);
  });

  it('a second cancellation is refused and sends no second email', async () => {
    await cancel();
    expect((await cancel()).status).toBe(409);
    expect(ctx.mail.sent).toHaveLength(1);
  });

  it('a change made by the hiker keeps the usual confirmation email', async () => {
    const res = await (await loginAs(ctx, 'marco@mail.it')).patch(`/api/bookings/${bID}`).send({ n_people: 3 });
    expect(res.status).toBe(200);
    const { text } = ctx.mail.sent[0];
    expect(text).toContain('Your reservation has been successfully updated. Here are your new booking details:');
    expect(text).not.toContain('The hut staff updated your reservation.');
  });
});
