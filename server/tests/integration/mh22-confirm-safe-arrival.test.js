import { beforeEach, afterEach, describe, it, expect, vi } from 'vitest';
import request from 'supertest';
import { DateTime } from 'luxon';
import { createTestContext, freezeTime, addHiker, addEmployee, loginAs } from '../helpers/app.js';

let ctx;
let user;
let agent;
let hID;
beforeEach(async () => {
  freezeTime();
  ctx = createTestContext();
  user = addHiker(ctx);
  addEmployee(ctx);
  hID = ctx.hikeDao.insert({
    uID: user.uID, destination: 'Lake', route: 'Trail',
    departure_time: '2026-12-02 08:00', expected_return: '2026-12-02 18:00',
  });
  agent = await loginAs(ctx, 'marco@mail.it');
});
afterEach(() => {
  vi.useRealTimers();
  ctx?.db.close();
});
describe('MH-22 completion and cancellation', () => {
  it('cancels a future hike and keeps the first timestamp on repeated requests', async () => {
    const first = await agent.post('/api/hikes/' + hID + '/complete').send({});
    expect(first.status).toBe(200);
    expect(first.body.hike.returned_at).toBe('2026-12-01 08:00');
    vi.setSystemTime(new Date('2026-12-01T10:00:00Z'));
    const again = await agent.post('/api/hikes/' + hID + '/complete').send({});
    expect(again.status).toBe(200);
    expect(again.body.hike.returned_at).toBe(first.body.hike.returned_at);
    expect((await agent.get('/api/hikes/mine')).body).toEqual([]);
  });
  it('confirms arrival after departure using server time', async () => {
    ctx.db.prepare('UPDATE hikes SET departure_time = ? WHERE hID = ?').run('2026-12-01 06:00', hID);
    const response = await agent.post('/api/hikes/' + hID + '/complete').send({});
    expect(response.status).toBe(200);
    expect(response.body.hike.returned_at).toBe(DateTime.now().setZone('Europe/Rome').toFormat('yyyy-MM-dd HH:mm'));
  });
  it('requires authentication and a hiker account', async () => {
    expect((await request(ctx.app).post('/api/hikes/' + hID + '/complete').send({})).status).toBe(401);
    const staff = await loginAs(ctx, 'elena@hut.it');
    expect((await staff.post('/api/hikes/' + hID + '/complete').send({})).status).toBe(403);
    expect(ctx.hikeDao.find(hID).returned_at).toBeNull();
  });
  it('hides hikes owned by another user and rejects unknown hikes', async () => {
    const staffID = ctx.db.prepare("SELECT uID FROM users WHERE role='employee'").get().uID;
    ctx.db.prepare('UPDATE hikes SET uID = ? WHERE hID = ?').run(staffID, hID);
    for (const id of [hID, 999999]) {
      expect((await agent.post('/api/hikes/' + id + '/complete').send({})).status).toBe(404);
    }
    expect(ctx.hikeDao.find(hID).returned_at).toBeNull();
  });
  it('rejects client timestamps and invalid identifiers', async () => {
    expect((await agent.post('/api/hikes/' + hID + '/complete').send({returned_at:'2020-01-01'})).status).toBe(400);
    expect((await agent.post('/api/hikes/bad/complete').send({})).status).toBe(400);
    expect(ctx.hikeDao.find(hID).returned_at).toBeNull();
  });
});

describe('Issue #100 overdue flag on /api/hikes/mine', () => {
  const mine = async () => (await agent.get('/api/hikes/mine')).body;
  const setTimes = (departure, expected) => ctx.db
    .prepare('UPDATE hikes SET departure_time = ?, expected_return = ? WHERE hID = ?')
    .run(departure, expected, hID);

  it('is false for a hike that has not started yet', async () => {
    expect((await mine()).map(h => h.overdue)).toEqual([false]);
  });

  it('is false for an on-time hike in progress', async () => {
    setTimes('2026-12-01 06:00', '2026-12-01 18:00');
    expect((await mine()).map(h => h.overdue)).toEqual([false]);
  });

  it('is true once the expected return has passed', async () => {
    setTimes('2026-11-30 08:00', '2026-11-30 18:00');
    expect((await mine()).map(h => h.overdue)).toEqual([true]);
  });
});

describe('MH-22 effects on the hikes monitored by the employees', () => {
  let staff;
  const complete = id => agent.post(`/api/hikes/${id}/complete`).send({});
  const activeIDs = async () => (await staff.get('/api/hikes/active')).body.map(h => h.hID);
  const startedHike = () => ctx.db.prepare('UPDATE hikes SET departure_time = ? WHERE hID = ?')
    .run('2026-12-01 06:00', hID);

  beforeEach(async () => {
    staff = await loginAs(ctx, 'elena@hut.it');
  });

  it('a cancelled hike never becomes active, even after its departure time', async () => {
    expect((await complete(hID)).status).toBe(200);
    vi.setSystemTime(new Date('2026-12-02T09:00:00Z')); // 2 Dec, 10:00 Rome: after the departure
    staff = await loginAs(ctx, 'elena@hut.it'); // the previous session lasted 8 hours
    expect(await activeIDs()).toEqual([]);
  });

  it('a hike disappears from the active hikes once the hiker confirms the arrival', async () => {
    startedHike();
    expect(await activeIDs()).toEqual([hID]);
    expect((await complete(hID)).status).toBe(200);
    expect(await activeIDs()).toEqual([]);
  });

  it('only removes the confirmed hike from the active hikes', async () => {
    startedHike();
    const other = ctx.hikeDao.insert({
      uID: user.uID, destination: 'Pass', route: 'Scree',
      departure_time: '2026-12-01 07:00', expected_return: '2026-12-01 19:00',
    });
    await complete(hID);
    expect(await activeIDs()).toEqual([other]);
  });

  it('confirms the arrival of a hike that is already overdue', async () => {
    ctx.db.prepare('UPDATE hikes SET departure_time = ?, expected_return = ? WHERE hID = ?')
      .run('2026-11-30 08:00', '2026-11-30 18:00', hID);
    expect(await activeIDs()).toEqual([hID]);
    const res = await complete(hID);
    expect(res.status).toBe(200);
    expect(res.body.hike.returned_at).toBe('2026-12-01 08:00');
    expect(await activeIDs()).toEqual([]);
  });

  it('keeps the first arrival time when the hiker confirms twice after departure', async () => {
    startedHike();
    const first = await complete(hID);
    vi.setSystemTime(new Date('2026-12-01T12:00:00Z'));
    const again = await complete(hID);
    expect(again.status).toBe(200);
    expect(again.body.hike.returned_at).toBe(first.body.hike.returned_at);
  });

  it('tells a cancellation from an arrival by comparing returned_at with departure_time', async () => {
    const cancelled = (await complete(hID)).body.hike;
    expect(cancelled.returned_at < cancelled.departure_time).toBe(true);

    const arrivedID = ctx.hikeDao.insert({
      uID: user.uID, destination: 'Pass', route: 'Scree',
      departure_time: '2026-12-01 06:00', expected_return: '2026-12-01 19:00',
    });
    const arrived = (await complete(arrivedID)).body.hike;
    expect(arrived.returned_at >= arrived.departure_time).toBe(true);
  });

  it('does not let another hiker complete the hike', async () => {
    addHiker(ctx, { name: 'Sara Verdi', email: 'sara@mail.it', phone: '3339998888' });
    const sara = await loginAs(ctx, 'sara@mail.it');
    expect((await sara.post(`/api/hikes/${hID}/complete`).send({})).status).toBe(404);
    expect(ctx.hikeDao.find(hID).returned_at).toBeNull();
    expect((await agent.get('/api/hikes/mine')).body.map(h => h.hID)).toEqual([hID]);
  });
});

describe('MH-22 hike DAO confirmReturn', () => {
  it('saves the time once and never overwrites it', () => {
    expect(ctx.hikeDao.confirmReturn(hID, user.uID, '2026-12-01 08:00')).toBe(true);
    expect(ctx.hikeDao.confirmReturn(hID, user.uID, '2026-12-01 09:00')).toBe(false);
    expect(ctx.hikeDao.find(hID).returned_at).toBe('2026-12-01 08:00');
  });

  it('changes nothing for a hike of another user or a hike that does not exist', () => {
    expect(ctx.hikeDao.confirmReturn(hID, user.uID + 100, '2026-12-01 08:00')).toBe(false);
    expect(ctx.hikeDao.confirmReturn(999999, user.uID, '2026-12-01 08:00')).toBe(false);
    expect(ctx.hikeDao.find(hID).returned_at).toBeNull();
  });

  it('accepts a time before the departure, which records a cancellation', () => {
    expect(ctx.hikeDao.confirmReturn(hID, user.uID, '2026-12-01 07:00')).toBe(true);
    expect(ctx.hikeDao.find(hID).returned_at).toBe('2026-12-01 07:00');
  });
});
