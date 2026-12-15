// MH-23 Register party members — integration tests (HTTP API + in-memory SQLite)
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import request from 'supertest';
import {
  createTestContext, freezeTime, addHiker, addEmployee, loginAs,
} from '../helpers/app.js';

let ctx, marco, sara, staff;

// Departs at 09:00, one hour after the frozen "now" (1 Dec 2026, 08:00 Europe/Rome)
const hike = {
  destination: 'Chiaretto Lake',
  route: 'Via the east ridge',
  departure_time: '2026-12-01 09:00',
  expected_return: '2026-12-01 17:30',
};
const eveningHike = { departure_time: '2026-12-01 18:00', expected_return: '2026-12-01 20:00' };
const people = (...names) => names.map(name => ({ name }));
const register = (agent, body) => agent.post('/api/hikes').send({ ...hike, ...body });
const hikesCount = () => ctx.db.prepare('SELECT COUNT(*) AS n FROM hikes').get().n;
const storedParticipants = hID => ctx.db.prepare(
  'SELECT position, name FROM hike_participants WHERE hID = ? ORDER BY position').all(hID);

beforeEach(async () => {
  freezeTime();
  ctx = createTestContext();
  addHiker(ctx);
  addHiker(ctx, { name: 'Sara Verdi', email: 'sara@mail.it', phone: '3339998888' });
  addEmployee(ctx);
  marco = await loginAs(ctx, 'marco@mail.it');
  sara = await loginAs(ctx, 'sara@mail.it');
  staff = await loginAs(ctx, 'elena@hut.it');
});
afterEach(() => {
  vi.useRealTimers();
  ctx.db.close();
});

describe('POST /api/hikes with participants', () => {
  it('registers the hike with its participants, in the order given', async () => {
    const res = await register(marco, { participants: people('Marco Bianchi', 'Sara Verdi', 'Luca Neri') });
    expect(res.status).toBe(201);
    expect(res.body.hike).toMatchObject({
      destination: 'Chiaretto Lake',
      party_size: 3,
      participants: [
        { position: 1, name: 'Marco Bianchi' },
        { position: 2, name: 'Sara Verdi' },
        { position: 3, name: 'Luca Neri' },
      ],
    });
    expect(storedParticipants(res.body.hike.hID)).toEqual(res.body.hike.participants);
  });

  it('derives the party size from the list', async () => {
    const res = await register(marco, { participants: people('Marco', 'Sara') });
    expect(res.body.hike.party_size).toBe(2);
  });

  it('accepts partial details: only some of the members can be listed', async () => {
    const res = await register(marco, { participants: people('Marco Bianchi') });
    expect(res.status).toBe(201);
    expect(res.body.hike).toMatchObject({ party_size: 1, participants: [{ position: 1, name: 'Marco Bianchi' }] });
  });

  it('trims the names of the participants', async () => {
    const res = await register(marco, { participants: people('  Marco ', ' Sara  ') });
    expect(res.body.hike.participants.map(p => p.name)).toEqual(['Marco', 'Sara']);
  });

  it('accepts two participants with the same name', async () => {
    const res = await register(marco, { participants: people('Luca', 'Luca') });
    expect(res.status).toBe(201);
    expect(res.body.hike.party_size).toBe(2);
  });

  it('accepts a party of 100 people', async () => {
    const hundred = Array.from({ length: 100 }, (_, i) => ({ name: `Hiker ${i + 1}` }));
    const res = await register(marco, { participants: hundred });
    expect(res.status).toBe(201);
    expect(res.body.hike.party_size).toBe(100);
  });

  it('saves participants and waypoints together', async () => {
    const res = await register(marco, {
      waypoints: [{ name: 'Viso Mozzo' }], participants: people('Marco', 'Sara') });
    expect(res.body.hike.waypoints).toEqual([{ position: 1, name: 'Viso Mozzo' }]);
    expect(res.body.hike.party_size).toBe(2);
  });

  it('registers a hike without any information about the party', async () => {
    const res = await register(marco, {});
    expect(res.status).toBe(201);
    expect(res.body.hike).toMatchObject({ participants: [], party_size: null });
  });

  it('stores a size without names and a partial list with optional phone', async () => {
    const sizeOnly = await register(marco, { party_size: 5 });
    expect(sizeOnly.body.hike).toMatchObject({ party_size: 5, participants: [] });
    const partial = await register(marco, { ...eveningHike, party_size: 5, participants: [
      { name: ' Marco ', phone: ' 123 ' }, { name: 'Sara', phone: ' ' },
    ] });
    expect(partial.status).toBe(201);
    const expected = { party_size: 5, participants: [
      { position: 1, name: 'Marco', phone: '123' }, { position: 2, name: 'Sara' },
    ] };
    expect(partial.body.hike).toMatchObject(expected);
    const hID = partial.body.hike.hID;
    expect((await marco.get(`/api/hikes/${hID}`)).body.hike).toMatchObject(expected);
    expect((await marco.get('/api/hikes/mine')).body.find(h => h.hID === hID)).toMatchObject(expected);
    expect((await marco.post(`/api/hikes/${hID}/complete`).send({})).body.hike).toMatchObject(expected);
  });

  it('reads the number of older participant rows when no size was stored', async () => {
    const hID = (await register(marco, {})).body.hike.hID;
    ctx.db.prepare('INSERT INTO hike_participants (hID, position, name) VALUES (?, 1, ?)').run(hID, 'Sara');
    expect((await marco.get(`/api/hikes/${hID}`)).body.hike.party_size).toBe(1);
  });
});

describe('POST /api/hikes — invalid participants', () => {
  it.each([
    ['an empty list', { participants: [] }],
    ['more than 100 participants', { participants: Array.from({ length: 101 }, () => ({ name: 'Hiker' })) }],
    ['a participant without a name', { participants: [{}] }],
    ['a blank name', { participants: people('Marco', '   ') }],
    ['a name that is not a string', { participants: [{ name: 42 }] }],
    ['a name longer than 200 characters', { participants: people('a'.repeat(201)) }],
    ['an unexpected participant field', { participants: [{ name: 'Marco', notes: 'hello' }] }],
    ['a phone that is not a string', { participants: [{ name: 'Marco', phone: 123 }] }],
    ['a phone longer than 50 characters', { participants: [{ name: 'Marco', phone: 'a'.repeat(51) }] }],
    ['participants that are not a list', { participants: 'Marco, Sara' }],
    ['a party size below the number of participants', { participants: people('Marco', 'Sara'), party_size: 1 }],
    ['a zero party size', { party_size: 0 }],
    ['a party size over 100', { party_size: 101 }],
    ['a fractional party size', { party_size: 1.5 }],
    ['a null party size', { party_size: null }],
  ])('answers 400 for %s and registers nothing', async (_, body) => {
    const res = await register(marco, body);
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
    expect(hikesCount()).toBe(0);
  });

  it('only lets hikers register a party', async () => {
    const res = await register(staff, { participants: people('Marco') });
    expect(res.status).toBe(403);
    expect(hikesCount()).toBe(0);
  });
});

describe('Reading the party of a hike', () => {
  let hID;
  beforeEach(async () => {
    hID = (await register(marco, { participants: people('Marco Bianchi', 'Sara Verdi') })).body.hike.hID;
  });

  it('shows the participants to the hiker who registered the hike', async () => {
    const res = await marco.get(`/api/hikes/${hID}`);
    expect(res.status).toBe(200);
    expect(res.body.hike).toMatchObject({
      hID, party_size: 2,
      participants: [{ position: 1, name: 'Marco Bianchi' }, { position: 2, name: 'Sara Verdi' }],
    });
  });

  it('shows the participants to an employee', async () => {
    const res = await staff.get(`/api/hikes/${hID}`);
    expect(res.status).toBe(200);
    expect(res.body.hike.party_size).toBe(2);
  });

  it('includes the participants in the list of the hiker\'s own hikes', async () => {
    const res = await marco.get('/api/hikes/mine');
    expect(res.body).toHaveLength(1);
    expect(res.body[0]).toMatchObject({ hID, party_size: 2 });
    expect(res.body[0].participants.map(p => p.name)).toEqual(['Marco Bianchi', 'Sara Verdi']);
  });

  it('keeps each hike with its own party', async () => {
    const other = (await register(marco, { ...eveningHike, participants: people('Luca Neri') })).body.hike.hID;
    expect((await marco.get(`/api/hikes/${hID}`)).body.hike.party_size).toBe(2);
    expect((await marco.get(`/api/hikes/${other}`)).body.hike.participants)
      .toEqual([{ position: 1, name: 'Luca Neri' }]);
  });

  it('includes the participants in the response when the hiker confirms the return', async () => {
    vi.setSystemTime(new Date('2026-12-01T09:00:00Z')); // 10:00 Europe/Rome, the hike has started
    const res = await marco.post(`/api/hikes/${hID}/complete`).send({});
    expect(res.status).toBe(200);
    expect(res.body.hike.party_size).toBe(2);
  });

  it('hides the party of a hike from another hiker', async () => {
    expect((await sara.get(`/api/hikes/${hID}`)).status).toBe(404);
  });

  it('requires a signed-in user', async () => {
    expect((await request(ctx.app).get(`/api/hikes/${hID}`)).status).toBe(401);
  });

  it('answers 404 for a hike that does not exist and 400 for a malformed id', async () => {
    expect((await staff.get('/api/hikes/999')).status).toBe(404);
    expect((await staff.get('/api/hikes/abc')).status).toBe(400);
  });

  it('shows an unknown party, not an empty one, for a hike registered without participants', async () => {
    const legacy = (await register(sara, {})).body.hike.hID;
    const res = await staff.get(`/api/hikes/${legacy}`);
    expect(res.body.hike).toMatchObject({ participants: [], party_size: null });
  });
});

describe('PATCH /api/hikes/:id/party', () => {
  let hID;
  const edit = (body, agent = marco, id = hID) => agent.patch(`/api/hikes/${id}/party`).send(body);
  const savedHike = async () => (await marco.get(`/api/hikes/${hID}`)).body.hike;

  beforeEach(async () => {
    hID = (await register(marco, { party_size: 3, participants: people('Marco', 'Sara') })).body.hike.hID;
  });

  it('replaces the whole list and the size', async () => {
    const res = await edit({ party_size: 4, participants: [
      { name: 'Anna', surname: 'Rossi', phone: '3330000000' }, { name: 'Luca' },
    ] });
    expect(res.status).toBe(200);
    expect(res.body.hike).toMatchObject({ hID, party_size: 4, participants: [
      { position: 1, name: 'Anna Rossi', phone: '3330000000' }, { position: 2, name: 'Luca' },
    ] });
    expect(await savedHike()).toEqual(res.body.hike);
  });

  it('keeps the fields that are not sent', async () => {
    expect((await edit({ party_size: 5 })).body.hike).toMatchObject({
      party_size: 5, participants: [{ name: 'Marco' }, { name: 'Sara' }] });
    expect((await edit({ participants: people('Luca') })).body.hike).toMatchObject({
      party_size: 5, participants: [{ name: 'Luca' }] });
  });

  it('an empty list removes the names and keeps the size', async () => {
    expect((await edit({ participants: [] })).body.hike).toMatchObject({ party_size: 3, participants: [] });
  });

  it('adds the party to a hike registered without it', async () => {
    const other = (await register(marco, eveningHike)).body.hike.hID;
    const res = await edit({ participants: people('Marco', 'Sara') }, marco, other);
    expect(res.body.hike.party_size).toBe(2);
  });

  it.each([
    ['an empty change', {}],
    ['an unknown field', { destination: 'Vizo Mozzo' }],
    ['more names than the size', { participants: people('A', 'B', 'C', 'D') }],
    ['a size below the names already stored', { party_size: 1 }],
  ])('rejects %s with 400 and changes nothing', async (_, body) => {
    const before = await savedHike();
    expect((await edit(body)).status).toBe(400);
    expect(await savedHike()).toEqual(before);
  });

  it('only the hiker who registered the hike can edit its party', async () => {
    expect((await edit({ party_size: 4 }, sara)).status).toBe(404);
    expect((await edit({ party_size: 4 }, staff)).status).toBe(403);
    expect((await edit({ party_size: 4 }, request(ctx.app))).status).toBe(401);
    expect((await edit({ party_size: 4 }, marco, 999)).status).toBe(404);
    expect((await edit({ party_size: 4 }, marco, 'abc')).status).toBe(400);
  });

  it('the party cannot be edited from the time of departure', async () => {
    vi.setSystemTime(new Date('2026-12-01T07:59:00Z')); // 08:59 Europe/Rome
    expect((await edit({ party_size: 4 })).status).toBe(200);
    vi.setSystemTime(new Date('2026-12-01T08:00:00Z')); // 09:00 Europe/Rome
    expect((await edit({ party_size: 5 })).status).toBe(409);
    expect((await savedHike()).party_size).toBe(4);
  });

  it('the party of a cancelled hike cannot be edited', async () => {
    await marco.post(`/api/hikes/${hID}/complete`).send({});
    expect((await edit({ party_size: 4 })).status).toBe(409);
  });
});
