// MH-25 Access emergency details — integration tests (hike DAO on the real schema and seed)
import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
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

let db;
let dao;

beforeEach(() => {
  db = openDb(':memory:');
  db.exec(schema);
  db.exec(seed);
  dao = createHikeDao(db);
});

afterEach(() => {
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
      hiker: { uID: 2, name: 'Marco Bianchi', email: 'marco@mail.it', phone: '3332220000' },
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
      uID: 3, name: 'Sara Verdi', email: 'sara@mail.it', phone: null,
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
