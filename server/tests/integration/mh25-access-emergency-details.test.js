// MH-25 Access emergency details — integration tests (hike DAO on the real schema and seed, HTTP API)
import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import request from 'supertest';
import { addEmployee, addHiker, createTestContext, freezeTime, loginAs, NOW, PASSWORD } from '../helpers/app.js';
import { openDb } from '../../db.js';
import { createHikeDao } from '../../dao/hikeDao.js';

const schema = readFileSync(new URL('../../../database/schema.sql', import.meta.url), 'utf8');
const seed = readFileSync(new URL('../../../database/seed.sql', import.meta.url), 'utf8');

const HIKE = {
  destination: 'Chiaretto Lake',
  route: 'via the east ridge',
  departure_time: '2026-12-01 08:00',
  expected_return: '2026-12-01 12:00',
};

const BEFORE_DEPARTURE = new Date('2026-11-30T12:00:00Z');

let db;
let dao;

beforeEach(() => {
  freezeTime(BEFORE_DEPARTURE);
  db = openDb(':memory:');
  db.exec(schema);
  db.exec(seed);
  dao = createHikeDao(db);
});

afterEach(() => {
  vi.useRealTimers();
  db?.close();
});

const hikeCount = () => db.prepare('SELECT COUNT(*) AS n FROM hikes').get().n;

describe('MH-259 emergency details of a hike', () => {
  it('returns the route, the times, the hiker\'s contacts, the waypoints and the party', () => {
    const { hID } = dao.createWithParty(
      { uID: 2, ...HIKE, party_size: 4 },
      [{ name: 'Vizo Mozzo' }, { name: 'Colle del Pas' }],
      [{ name: 'Sara Verdi', phone: '3331112222' }, { name: 'Luca Neri' }],
    );

    expect(dao.emergencyDetails(hID)).toEqual({
      ...dao.find(hID),
      hiker: {
        uID: 2, name: 'Marco Bianchi', email: 'marco@mail.it', phone: '3332220000',
        notes: 'Registered mountain guide',
      },
      emergency_contact: { name: 'Giulia Bianchi', phone: '3339990000' },
    });
    expect(dao.emergencyDetails(hID)).toMatchObject({
      ...HIKE,
      returned_at: null,
      waypoints: [{ position: 1, name: 'Vizo Mozzo' }, { position: 2, name: 'Colle del Pas' }],
      party_size: 4,
      participants: [
        { position: 1, name: 'Sara Verdi', phone: '3331112222' },
        { position: 2, name: 'Luca Neri' },
      ],
    });
  });

  it('the hiker\'s phone is null when the profile has none', () => {
    const { hID } = dao.createWithParty({ uID: 3, ...HIKE }, [], []);
    expect(dao.emergencyDetails(hID).hiker).toEqual({
      uID: 3, name: 'Sara Verdi', email: 'sara@mail.it', phone: null, notes: null,
    });
  });

  it('a hike without party information has no participants and an unknown size', () => {
    const { hID } = dao.createWithParty({ uID: 2, ...HIKE }, [], []);
    expect(dao.emergencyDetails(hID)).toMatchObject({ waypoints: [], participants: [], party_size: null });
  });

  it('does not check whether the hike is overdue', () => {
    const { hID } = dao.createWithParty({ uID: 2, ...HIKE }, [], []);
    db.prepare("UPDATE hikes SET returned_at = '2026-12-01 11:00' WHERE hID = ?").run(hID);
    expect(dao.emergencyDetails(hID)).toMatchObject({ hID, returned_at: '2026-12-01 11:00' });
  });

  it('returns undefined for an unknown hike', () => {
    expect(dao.emergencyDetails(999)).toBeUndefined();
  });
});

describe('MH-260 a single table for the party of a hike', () => {
  it('the old hike_party_members table no longer exists', () => {
    const table = db.prepare("SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?");
    expect(table.get('hike_party_members')).toBeUndefined();
    expect(table.get('hike_participants')).toEqual({ name: 'hike_participants' });
  });

  it('the party no longer has the legacy party_members field', () => {
    const { hID } = dao.createWithParty({ uID: 2, ...HIKE, party_size: 2 }, [], [{ name: 'Sara' }]);
    expect(dao.find(hID)).not.toHaveProperty('party_members');
    expect(dao.readParty(hID)).toEqual({ participants: [{ position: 1, name: 'Sara' }], party_size: 2 });
  });

  it('without a stored size, the number of participants is the size', () => {
    const hID = dao.insert({ uID: 2, ...HIKE });
    dao.addParticipants(hID, [{ name: 'Sara' }, { name: 'Luca', phone: '123' }]);
    expect(dao.readParty(hID)).toMatchObject({ party_size: 2 });
  });

  it('a blank phone is refused and the whole hike is cancelled', () => {
    const before = hikeCount();
    expect(() => dao.createWithParty({ uID: 2, ...HIKE }, [], [{ name: 'Sara', phone: '   ' }])).toThrow();
    expect(hikeCount()).toBe(before);
  });

  it('a blank name is refused and the whole hike is cancelled', () => {
    const before = hikeCount();
    expect(() => dao.createWithParty({ uID: 2, ...HIKE }, [], [{ name: '  ' }])).toThrow();
    expect(hikeCount()).toBe(before);
  });
});

describe('GET /api/hikes/:id/emergency', () => {
  let ctx, marco, wardenAgent, overdue;

  const hike = (times, waypoints = [], participants = [], party_size) => {
    vi.setSystemTime(BEFORE_DEPARTURE);
    const { hID } = ctx.hikeDao.createWithParty(
      { uID: marco.uID, destination: 'Chiaretto Lake', route: 'via the east ridge', ...times, party_size },
      waypoints, participants,
    );
    vi.setSystemTime(NOW);
    return hID;
  };
  const emergency = (id, agent = wardenAgent) => agent.get(`/api/hikes/${id}/emergency`);

  beforeEach(async () => {
    freezeTime();
    ctx = createTestContext();
    marco = addHiker(ctx);
    addEmployee(ctx);
    const warden = addEmployee(ctx, { name: 'Walter Rossi', email: 'walter@hut.it' });
    ctx.db.prepare("UPDATE users SET role = 'warden' WHERE uID = ?").run(warden.uID);
    wardenAgent = await loginAs(ctx, 'walter@hut.it');
    overdue = hike(
      { departure_time: '2026-12-01 05:00', expected_return: '2026-12-01 07:00' },
      [{ name: 'Vizo Mozzo' }, { name: 'Colle del Pas' }],
      [{ name: 'Sara Verdi', phone: '3331112222' }, { name: 'Luca Neri' }],
      3,
    );
  });

  it('the warden gets the route, the times, the hiker\'s contacts and the party of an overdue hike', async () => {
    const res = await emergency(overdue);
    expect(res.status).toBe(200);
    expect(res.headers['cache-control']).toBe('no-store');
    expect(res.body).toMatchObject({
      hID: overdue,
      destination: 'Chiaretto Lake',
      route: 'via the east ridge',
      departure_time: '2026-12-01 05:00',
      expected_return: '2026-12-01 07:00',
      overdue: true,
      hiker: { uID: marco.uID, name: 'Marco Bianchi', email: 'marco@mail.it', phone: '3332220000' },
      waypoints: [{ position: 1, name: 'Vizo Mozzo' }, { position: 2, name: 'Colle del Pas' }],
      party_size: 3,
      participants: [
        { position: 1, name: 'Sara Verdi', phone: '3331112222' },
        { position: 2, name: 'Luca Neri' },
      ],
    });
  });

  it('the warden gets the notes and the emergency contact given by the hiker at registration', async () => {
    const res = await request(ctx.app).post('/api/users').send({
      name: 'Luca Neri', email: 'luca@mail.it', phone: '3334440000', password: PASSWORD,
      notes: 'Registered mountain guide',
      emergency_contact_name: 'Giulia Neri', emergency_contact_phone: '3339990000',
    });
    expect(res.status).toBe(201);
    marco = res.body;
    const hID = hike({ departure_time: '2026-12-01 05:00', expected_return: '2026-12-01 07:00' });

    expect((await emergency(hID)).body).toMatchObject({
      hiker: { name: 'Luca Neri', phone: '3334440000', notes: 'Registered mountain guide' },
      emergency_contact: { name: 'Giulia Neri', phone: '3339990000' },
    });
  });

  it('notes and emergency contact are null when the hiker did not give them', async () => {
    expect((await emergency(overdue)).body).toMatchObject({ hiker: { notes: null }, emergency_contact: null });
  });

  it('a registration with an incomplete emergency contact is refused', async () => {
    const res = await request(ctx.app).post('/api/users').send({
      name: 'Luca Neri', email: 'luca@mail.it', phone: '3334440000', password: PASSWORD,
      emergency_contact_name: 'Giulia Neri',
    });
    expect(res.status).toBe(400);
    expect(ctx.db.prepare("SELECT COUNT(*) AS n FROM users WHERE email = 'luca@mail.it'").get().n).toBe(0);
  });

  it('a hike without party information has no waypoints and no participants', async () => {
    const solo = hike({ departure_time: '2026-12-01 03:00', expected_return: '2026-12-01 05:00' });
    expect((await emergency(solo)).body).toMatchObject({ waypoints: [], participants: [] });
  });

  it('only the warden can see the emergency details', async () => {
    expect((await emergency(overdue, await loginAs(ctx, 'elena@hut.it'))).status).toBe(403);
    expect((await emergency(overdue, await loginAs(ctx, 'marco@mail.it'))).status).toBe(403);
    expect((await emergency(overdue, request(ctx.app))).status).toBe(401);
  });

  it('rejects an invalid id with 400 and an unknown hike with 404', async () => {
    expect((await emergency('abc')).status).toBe(400);
    expect((await emergency(0)).status).toBe(400);
    expect((await emergency(999)).status).toBe(404);
  });

  it('refuses a hike that is not yet due back', async () => {
    const onTime = hike({ departure_time: '2026-12-01 07:30', expected_return: '2026-12-01 12:00' });
    const res = await emergency(onTime);
    expect(res.status).toBe(409);
    expect(res.body.error.message).toBe('Emergency details are only available for overdue hikes');
  });

  it('refuses a hike whose hiker has already returned', async () => {
    ctx.db.prepare("UPDATE hikes SET returned_at = '2026-12-01 07:45' WHERE hID = ?").run(overdue);
    expect((await emergency(overdue)).status).toBe(409);
  });

  it('the list of active hikes tells the warden which ones are overdue', async () => {
    const onTime = hike({ departure_time: '2026-12-01 07:30', expected_return: '2026-12-01 12:00' });
    const res = await wardenAgent.get('/api/hikes/active');
    expect(res.status).toBe(200);
    const flags = Object.fromEntries(res.body.map(h => [h.hID, h.overdue]));
    expect(flags).toEqual({ [overdue]: true, [onTime]: false });
  });
});
