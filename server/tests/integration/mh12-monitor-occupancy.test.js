// MH-12 Monitor occupancy — integration tests (HTTP API + in-memory SQLite)
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import request from 'supertest';
import {
  createTestContext, freezeTime, addHiker, addEmployee, addSlot, loginAs,
} from '../helpers/app.js';

let ctx, staff, marco, sara, saraUser;

const occupancy = query => staff.get('/api/occupancy').query(query);
const slotOf = (res, tsID) => res.body.slots.find(s => s.tsID === tsID);

beforeEach(async () => {
  freezeTime(); // 1 Dec 2026, 08:00 Europe/Rome
  ctx = createTestContext();
  addHiker(ctx);
  saraUser = addHiker(ctx, { name: 'Sara Verdi', email: 'sara@mail.it', phone: '3339998888' });
  addEmployee(ctx);
  staff = await loginAs(ctx, 'elena@hut.it');
  marco = await loginAs(ctx, 'marco@mail.it');
  sara = await loginAs(ctx, 'sara@mail.it');
});
afterEach(() => {
  vi.useRealTimers();
  ctx.db.close();
});

describe('GET /api/occupancy — access', () => {
  it('requires a signed-in user', async () => {
    const res = await request(ctx.app).get('/api/occupancy').query({ date: '2026-12-03' });
    expect(res.status).toBe(401);
  });

  it('is not available to hikers', async () => {
    const res = await marco.get('/api/occupancy').query({ date: '2026-12-03' });
    expect(res.status).toBe(403);
  });

  it('is available to employees', async () => {
    const res = await occupancy({ date: '2026-12-03' });
    expect(res.status).toBe(200);
  });
});

describe('GET /api/occupancy — booked and remaining capacity', () => {
  it('shows the full capacity as remaining when nobody has booked', async () => {
    const lunch = addSlot(ctx, '2026-12-03 12:00', '2026-12-03 13:00', { 1: 4, 2: 6 });
    const res = await occupancy({ date: '2026-12-03' });
    expect(res.body).toEqual({
      period: 'day', from: '2026-12-03 00:00', to: '2026-12-04 00:00',
      slots: [{
        tsID: lunch, start_time: '2026-12-03 12:00', end_time: '2026-12-03 13:00',
        total_capacity: 10, booked_seats: 0, remaining_seats: 10,
      }],
    });
  });

  it('counts the seats of every booking in the slot, not the number of bookings', async () => {
    const lunch = addSlot(ctx, '2026-12-03 12:00', '2026-12-03 13:00', { 1: 4, 2: 6 });
    expect((await marco.post('/api/bookings').send({ tsID: lunch, n_people: 3 })).status).toBe(201);
    expect((await sara.post('/api/bookings').send({ tsID: lunch, n_people: 2 })).status).toBe(201);
    const slot = slotOf(await occupancy({ date: '2026-12-03' }), lunch);
    expect(slot).toMatchObject({ total_capacity: 10, booked_seats: 5, remaining_seats: 5 });
  });

  it('counts a party spread over several tables once per seat', async () => {
    const lunch = addSlot(ctx, '2026-12-03 12:00', '2026-12-03 13:00', { 1: 2, 2: 2, 3: 2 });
    expect((await marco.post('/api/bookings').send({ tsID: lunch, n_people: 5 })).status).toBe(201);
    const slot = slotOf(await occupancy({ date: '2026-12-03' }), lunch);
    expect(slot).toMatchObject({ total_capacity: 6, booked_seats: 5, remaining_seats: 1 });
  });

  it('shows zero remaining seats when the slot is fully booked', async () => {
    const lunch = addSlot(ctx, '2026-12-03 12:00', '2026-12-03 13:00', { 1: 4 });
    await marco.post('/api/bookings').send({ tsID: lunch, n_people: 4 });
    const slot = slotOf(await occupancy({ date: '2026-12-03' }), lunch);
    expect(slot).toMatchObject({ total_capacity: 4, booked_seats: 4, remaining_seats: 0 });
  });

  it('shows zero capacity for a slot whose tables are not defined yet', async () => {
    const dinner = addSlot(ctx, '2026-12-03 19:00', '2026-12-03 20:00', {});
    const slot = slotOf(await occupancy({ date: '2026-12-03' }), dinner);
    expect(slot).toMatchObject({ total_capacity: 0, booked_seats: 0, remaining_seats: 0 });
  });

  it('counts bookings entered by an employee for a hiker', async () => {
    const lunch = addSlot(ctx, '2026-12-03 12:00', '2026-12-03 13:00', { 1: 4, 2: 4 });
    const res = await staff.post('/api/staff/bookings').send({
      hiker: { mode: 'existing', uID: saraUser.uID }, tsID: lunch, n_people: 3 });
    expect(res.status).toBe(201);
    const slot = slotOf(await occupancy({ date: '2026-12-03' }), lunch);
    expect(slot).toMatchObject({ booked_seats: 3, remaining_seats: 5 });
  });

  it('keeps the occupancy of each slot separate', async () => {
    const lunch = addSlot(ctx, '2026-12-03 12:00', '2026-12-03 13:00', { 1: 4 });
    const dinner = addSlot(ctx, '2026-12-03 19:00', '2026-12-03 20:00', { 1: 6 });
    await marco.post('/api/bookings').send({ tsID: lunch, n_people: 3 });
    await sara.post('/api/bookings').send({ tsID: dinner, n_people: 1 });
    const res = await occupancy({ date: '2026-12-03' });
    expect(slotOf(res, lunch)).toMatchObject({ booked_seats: 3, remaining_seats: 1 });
    expect(slotOf(res, dinner)).toMatchObject({ booked_seats: 1, remaining_seats: 5 });
  });
});

describe('GET /api/occupancy — the figures follow booking changes', () => {
  it('releases the seats when a booking is cancelled', async () => {
    const lunch = addSlot(ctx, '2026-12-03 12:00', '2026-12-03 13:00', { 1: 4, 2: 4 });
    const bID = (await marco.post('/api/bookings').send({ tsID: lunch, n_people: 4 })).body.booking.bID;
    expect(slotOf(await occupancy({ date: '2026-12-03' }), lunch).booked_seats).toBe(4);
    expect((await marco.delete(`/api/bookings/${bID}`)).status).toBe(204);
    const slot = slotOf(await occupancy({ date: '2026-12-03' }), lunch);
    expect(slot).toMatchObject({ booked_seats: 0, remaining_seats: 8 });
  });

  it('follows a change of party size', async () => {
    const lunch = addSlot(ctx, '2026-12-05 12:00', '2026-12-05 13:00', { 1: 4, 2: 4 });
    const bID = (await marco.post('/api/bookings').send({ tsID: lunch, n_people: 2 })).body.booking.bID;
    expect((await marco.patch(`/api/bookings/${bID}`).send({ n_people: 6 })).status).toBe(200);
    const slot = slotOf(await occupancy({ date: '2026-12-05' }), lunch);
    expect(slot).toMatchObject({ booked_seats: 6, remaining_seats: 2 });
  });

  it('only reads the data: asking twice does not change anything', async () => {
    const lunch = addSlot(ctx, '2026-12-03 12:00', '2026-12-03 13:00', { 1: 4 });
    await marco.post('/api/bookings').send({ tsID: lunch, n_people: 2 });
    const first = await occupancy({ date: '2026-12-03' });
    const second = await occupancy({ date: '2026-12-03' });
    expect(second.body).toEqual(first.body);
  });
});

describe('GET /api/occupancy — which slots are listed', () => {
  it('lists every slot of the day ordered by start time, including past slots', async () => {
    const dinner = addSlot(ctx, '2026-12-01 19:00', '2026-12-01 20:00', { 1: 4 });
    const breakfast = addSlot(ctx, '2026-12-01 07:00', '2026-12-01 07:30', { 1: 4 });
    const lunch = addSlot(ctx, '2026-12-01 12:00', '2026-12-01 13:00', { 1: 4 });
    const res = await occupancy({ date: '2026-12-01' });
    expect(res.body.slots.map(s => s.tsID)).toEqual([breakfast, lunch, dinner]);
  });

  it('excludes slots of the previous and of the next day', async () => {
    addSlot(ctx, '2026-12-02 23:00', '2026-12-02 23:30', { 1: 4 });
    const first = addSlot(ctx, '2026-12-03 00:00', '2026-12-03 01:00', { 1: 4 });
    const last = addSlot(ctx, '2026-12-03 23:00', '2026-12-03 23:59', { 1: 4 });
    addSlot(ctx, '2026-12-04 00:00', '2026-12-04 01:00', { 1: 4 });
    const res = await occupancy({ date: '2026-12-03' });
    expect(res.body.slots.map(s => s.tsID)).toEqual([first, last]);
  });

  it('returns an empty list for a day without slots', async () => {
    addSlot(ctx, '2026-12-03 12:00', '2026-12-03 13:00', { 1: 4 });
    const res = await occupancy({ date: '2026-12-10' });
    expect(res.status).toBe(200);
    expect(res.body.slots).toEqual([]);
  });

  it('lists the slots of the whole week, from Monday to Sunday', async () => {
    addSlot(ctx, '2026-11-29 12:00', '2026-11-29 13:00', { 1: 4 }); // previous Sunday
    const monday = addSlot(ctx, '2026-11-30 12:00', '2026-11-30 13:00', { 1: 4 });
    const thursday = addSlot(ctx, '2026-12-03 19:00', '2026-12-03 20:00', { 1: 4 });
    const sunday = addSlot(ctx, '2026-12-06 19:00', '2026-12-06 20:00', { 1: 4 });
    addSlot(ctx, '2026-12-07 12:00', '2026-12-07 13:00', { 1: 4 }); // next Monday
    const res = await occupancy({ date: '2026-12-03', period: 'week' });
    expect(res.body).toMatchObject({ period: 'week', from: '2026-11-30 00:00', to: '2026-12-07 00:00' });
    expect(res.body.slots.map(s => s.tsID)).toEqual([monday, thursday, sunday]);
  });
});

describe('GET /api/occupancy — invalid requests', () => {
  it.each([
    ['without a date', {}],
    ['with a date that does not exist', { date: '2026-02-30' }],
    ['with an unknown period', { date: '2026-12-03', period: 'month' }],
    ['with an unexpected field', { date: '2026-12-03', partySize: 2 }],
  ])('answers 400 %s', async (_, query) => {
    const res = await occupancy(query);
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
  });
});
