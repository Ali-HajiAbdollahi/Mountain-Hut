// MH-15 Cancel a reservation — integration tests (booking and slot DAOs on the real schema and seed, HTTP API)
import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import request from 'supertest';
import { addEmployee, addHiker, addSlot, createTestContext, freezeTime, loginAs, seatsOf } from '../helpers/app.js';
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

describe('Reservations of the hut through the HTTP API', () => {
  let ctx, marco, warden, staff, wardenAgent, lunch, bID, temporary;

  const book = async (hiker, n_people = 4) => (await staff.post('/api/staff/bookings').send({
    hiker, tsID: lunch, n_people, requirements: [{ description: 'Nut allergy', allergy: true, n_people: 1 }],
  })).body.booking.bID;
  const cancel = (body, id = bID, agent = wardenAgent) =>
    agent.post(`/api/staff/bookings/${id}/cancel`).send(body);

  beforeEach(async () => {
    freezeTime();
    ctx = createTestContext();
    marco = addHiker(ctx);
    addEmployee(ctx);
    warden = addEmployee(ctx, { name: 'Walter Rossi', email: 'walter@hut.it' });
    ctx.db.prepare("UPDATE users SET role = 'warden' WHERE uID = ?").run(warden.uID);
    lunch = addSlot(ctx, '2026-12-05 12:00', '2026-12-05 13:00', { 1: 4, 2: 6 });
    staff = await loginAs(ctx, 'elena@hut.it');
    wardenAgent = await loginAs(ctx, 'walter@hut.it');
    bID = await book({ mode: 'existing', uID: marco.uID });
    temporary = await book({ mode: 'temporary', name: 'Rossi Group' }, 2);
    ctx.mail.sent.length = 0;
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  describe('POST /api/staff/bookings/:id/cancel', () => {
    it('the warden cancels the reservation and the hiker is emailed with the reason', async () => {
      const res = await cancel({ reason: ' Kitchen closed ' });
      expect(res.status).toBe(200);
      expect(res.body.booking).toMatchObject({
        bID, status: 'cancelled', cancelled_by: warden.uID, cancel_reason: 'Kitchen closed', tables: [],
        requirements: [expect.objectContaining({ description: 'Nut allergy' })],
      });
      expect(res.body.booking.cancelled_at).toMatch(TIMESTAMP);
      expect(res.body.notification).toMatchObject({ status: 'accepted' });
      expect(seatsOf(ctx, bID)).toEqual({});
      expect(ctx.mail.sent).toEqual([expect.objectContaining({
        to: 'marco@mail.it', subject: `Mountain Hut: reservation cancelled (MH-${bID})`,
      })]);
      expect(ctx.mail.sent[0].text).toContain('Reason: Kitchen closed');
      expect(ctx.mail.sent[0].text).toContain('Meal: 2026-12-05 12:00 (Europe/Rome)');
    });

    it('works without a body and without a reason', async () => {
      const res = await wardenAgent.post(`/api/staff/bookings/${bID}/cancel`);
      expect(res.status).toBe(200);
      expect(res.body.booking).toMatchObject({ status: 'cancelled', cancel_reason: null });
      expect(ctx.mail.sent[0].text).not.toContain('Reason');
    });

    it('frees the seats for other parties', async () => {
      await cancel({});
      expect((await staff.post('/api/staff/bookings').send({
        hiker: { mode: 'temporary', name: 'Bianchi Group' }, tsID: lunch, n_people: 8,
      })).status).toBe(201);
    });

    it('only the warden can cancel', async () => {
      const marcoAgent = await loginAs(ctx, 'marco@mail.it');
      expect((await cancel({}, bID, staff)).status).toBe(403);
      expect((await cancel({}, bID, marcoAgent)).status).toBe(403);
      expect((await cancel({}, bID, request(ctx.app))).status).toBe(401);
      expect((await staff.get('/api/staff/bookings').query({ status: 'cancelled' })).body).toEqual([]);
    });

    it('a reservation cannot be cancelled twice', async () => {
      await cancel({ reason: 'First' });
      const res = await cancel({ reason: 'Second' });
      expect(res.status).toBe(409);
      expect((await staff.get('/api/staff/bookings')).body[0].cancel_reason).toBe('First');
    });

    it.each([
      ['a blank reason', { reason: '  ' }],
    ])('rejects %s with 400', async (_, body) => {
      expect((await cancel(body)).status).toBe(400);
    });

    it('rejects an invalid id with 400 and an unknown reservation with 404', async () => {
      expect((await wardenAgent.post('/api/staff/bookings/x/cancel').send({})).status).toBe(400);
      expect((await cancel({}, 999)).status).toBe(404);
    });
  });

  describe('after the cancellation (MH-265)', () => {
    let marcoAgent;

    beforeEach(async () => {
      await cancel({ reason: 'Kitchen closed' });
      marcoAgent = await loginAs(ctx, 'marco@mail.it');
    });

    it('the hiker still sees the reservation as cancelled', async () => {
      const res = await marcoAgent.get('/api/bookings');
      expect(res.body).toEqual([expect.objectContaining({ bID, status: 'cancelled', cancel_reason: 'Kitchen closed' })]);
    });

    it('the hiker can neither delete nor change it', async () => {
      expect((await marcoAgent.delete(`/api/bookings/${bID}`)).status).toBe(409);
      expect((await marcoAgent.patch(`/api/bookings/${bID}`).send({ n_people: 2 })).status).toBe(409);
      expect((await marcoAgent.get(`/api/bookings/${bID}`)).body.status).toBe('cancelled');
    });

    it('the staff cannot change it', async () => {
      expect((await staff.patch(`/api/staff/bookings/${bID}`).send({ n_people: 2 })).status).toBe(409);
    });
  });

  describe('GET /api/staff/bookings', () => {
    it('lists the reservations of the hut for employees and wardens', async () => {
      await cancel({}, temporary);
      for (const agent of [staff, wardenAgent]) {
        const res = await agent.get('/api/staff/bookings');
        expect(res.status).toBe(200);
        expect(res.body.map(b => [b.bID, b.status])).toEqual([[bID, 'active'], [temporary, 'cancelled']]);
      }
    });

    it('filters by date and status', async () => {
      await cancel({}, temporary);
      expect((await staff.get('/api/staff/bookings').query({ status: 'cancelled' })).body.map(b => b.bID))
        .toEqual([temporary]);
      expect((await staff.get('/api/staff/bookings').query({ date: '2026-12-05', status: 'active' })).body
        .map(b => b.bID)).toEqual([bID]);
      expect((await staff.get('/api/staff/bookings').query({ date: '2026-12-06' })).body).toEqual([]);
    });

    it('rejects invalid filters with 400', async () => {
      expect((await staff.get('/api/staff/bookings').query({ date: '5/12/2026' })).status).toBe(400);
      expect((await staff.get('/api/staff/bookings').query({ status: 'deleted' })).status).toBe(400);
      expect((await staff.get('/api/staff/bookings').query({ uID: 1 })).status).toBe(400);
    });
  });

  describe('MH-262 the warden can use the other staff operations', () => {
    it('searches hikers and books for them', async () => {
      expect((await wardenAgent.get('/api/staff/hikers').query({ query: 'marco' })).body.hikers)
        .toEqual([expect.objectContaining({ uID: marco.uID })]);
      const res = await wardenAgent.post('/api/staff/bookings').send({
        hiker: { mode: 'temporary', name: 'Verdi Group' }, tsID: lunch, n_people: 2,
      });
      expect(res.status).toBe(201);
      expect(res.body.booking.created_by).toBe(warden.uID);
    });
  });
});
