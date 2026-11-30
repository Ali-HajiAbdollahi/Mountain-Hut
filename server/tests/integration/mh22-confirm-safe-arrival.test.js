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
