// MH-22 Confirm safe arrival — unit tests (hikeService.complete with a fake DAO)
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { createHikeService } from '../../services/hikeService.js';
import { ForbiddenError, NotFoundError } from '../../errors.js';

const marco = { uID: 7, role: 'hiker' };

function storedHike(overrides = {}) {
  return {
    hID: 3,
    uID: 7,
    destination: 'Chiaretto Lake',
    route: 'Via the east ridge',
    departure_time: '2026-12-01 09:00',
    expected_return: '2026-12-01 17:30',
    returned_at: null,
    ...overrides,
  };
}

// Fake DAO: find() returns the stored hike, confirmReturn() records the time like the real DAO
// would, and atomic() remembers whether the work ran inside the transaction.
function fakeDao(hike = storedHike()) {
  let current = hike;
  const dao = {
    insideTransaction: false,
    find: vi.fn(hID => (current && current.hID === hID ? { ...current } : undefined)),
    confirmReturn: vi.fn((hID, uID, returnedAt) => {
      expect(dao.insideTransaction).toBe(true);
      current = { ...current, returned_at: returnedAt };
      return true;
    }),
    atomic: vi.fn(action => {
      dao.insideTransaction = true;
      try { return action(); } finally { dao.insideTransaction = false; }
    }),
  };
  return dao;
}

function at(isoUtc) {
  vi.setSystemTime(new Date(isoUtc));
}

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['Date'] });
  at('2026-12-01T07:00:00Z'); // 1 Dec 2026, 08:00 Europe/Rome
});
afterEach(() => {
  vi.useRealTimers();
});

describe('hikeService.listMine — overdue flag', () => {
  const listWith = hikes => createHikeService({ listOwnedOpen: vi.fn(() => hikes) }).listMine(marco);

  it('flags only the hikes whose expected return has passed', () => {
    const result = listWith([
      storedHike({ hID: 1, expected_return: '2026-12-01 08:00' }),
      storedHike({ hID: 2, expected_return: '2026-12-01 08:01' }),
      storedHike({ hID: 3, departure_time: '2026-12-05 09:00', expected_return: '2026-12-05 17:00' }),
      storedHike({ hID: 4, expected_return: '2026-11-30 17:00' }),
    ]);
    expect(result.map(h => [h.hID, h.overdue])).toEqual([[1, false], [2, false], [3, false], [4, true]]);
  });

  it('keeps the other fields of the hike', () => {
    const [hike] = listWith([storedHike()]);
    expect(hike).toMatchObject(storedHike());
  });

  it('still refuses non-hikers', () => {
    expect(() => createHikeService({}).listMine({ uID: 1, role: 'employee' })).toThrow(ForbiddenError);
  });
});

describe('hikeService.complete — who can complete a hike', () => {
  it.each([
    ['an employee', { uID: 1, role: 'employee' }],
    ['nobody signed in', undefined],
  ])('refuses %s and does not touch the hike', (_, user) => {
    const dao = fakeDao();
    expect(() => createHikeService(dao).complete(3, user)).toThrow(ForbiddenError);
    expect(dao.atomic).not.toHaveBeenCalled();
    expect(dao.confirmReturn).not.toHaveBeenCalled();
  });

  it('answers not found for a hike that does not exist', () => {
    const dao = fakeDao();
    expect(() => createHikeService(dao).complete(99, marco)).toThrow(NotFoundError);
    expect(dao.confirmReturn).not.toHaveBeenCalled();
  });

  it('answers not found for the hike of another hiker, without revealing it exists', () => {
    const dao = fakeDao(storedHike({ uID: 8 }));
    expect(() => createHikeService(dao).complete(3, marco)).toThrow(NotFoundError);
    expect(dao.confirmReturn).not.toHaveBeenCalled();
  });
});

describe('hikeService.complete — confirming the return', () => {
  it('records the current hut time when the hike has started', () => {
    at('2026-12-01T10:15:00Z'); // 11:15 in Rome, after the 09:00 departure
    const dao = fakeDao();
    const result = createHikeService(dao).complete(3, marco);
    expect(dao.confirmReturn).toHaveBeenCalledWith(3, 7, '2026-12-01 11:15');
    expect(result.returned_at).toBe('2026-12-01 11:15');
  });

  it('also confirms a hike that is already overdue', () => {
    at('2026-12-01T19:00:00Z'); // 20:00 in Rome, after the 17:30 expected return
    const dao = fakeDao();
    expect(createHikeService(dao).complete(3, marco).returned_at).toBe('2026-12-01 20:00');
  });

  it('returns the hike as saved by the DAO after the update', () => {
    const dao = fakeDao();
    createHikeService(dao).complete(3, marco);
    expect(dao.find).toHaveBeenCalledTimes(2);
  });

  it('runs the check and the update in a single transaction', () => {
    const dao = fakeDao();
    createHikeService(dao).complete(3, marco);
    expect(dao.atomic).toHaveBeenCalledTimes(1);
  });
});

describe('hikeService.complete — cancelling a hike before it starts', () => {
  it('records the current time even if the departure is still in the future', () => {
    const dao = fakeDao(storedHike({ departure_time: '2026-12-02 09:00', expected_return: '2026-12-02 17:00' }));
    const result = createHikeService(dao).complete(3, marco);
    expect(dao.confirmReturn).toHaveBeenCalledWith(3, 7, '2026-12-01 08:00');
    expect(result.returned_at < result.departure_time).toBe(true);
  });

  it('cancels a hike one minute before its departure', () => {
    at('2026-12-01T07:59:00Z'); // 08:59 in Rome, departure at 09:00
    const dao = fakeDao();
    expect(createHikeService(dao).complete(3, marco).returned_at).toBe('2026-12-01 08:59');
  });
});

describe('hikeService.complete — a hike that is already completed', () => {
  it('returns it unchanged and does not save a new time', () => {
    const dao = fakeDao(storedHike({ returned_at: '2026-12-01 07:30' }));
    at('2026-12-01T15:00:00Z');
    const result = createHikeService(dao).complete(3, marco);
    expect(result.returned_at).toBe('2026-12-01 07:30');
    expect(dao.confirmReturn).not.toHaveBeenCalled();
  });

  it('keeps the first time when the hiker confirms twice', () => {
    const dao = fakeDao();
    const service = createHikeService(dao);
    at('2026-12-01T10:00:00Z');
    service.complete(3, marco);
    at('2026-12-01T12:00:00Z');
    expect(service.complete(3, marco).returned_at).toBe('2026-12-01 11:00');
    expect(dao.confirmReturn).toHaveBeenCalledTimes(1);
  });
});

describe('hikeService.complete — hut time zone', () => {
  it.each([
    ['in winter (UTC+1)', '2026-12-01T10:00:00Z', '2026-12-01 11:00'],
    ['in summer (UTC+2)', '2026-07-15T10:00:00Z', '2026-07-15 12:00'],
    ['when UTC is still on the previous day', '2026-12-31T23:30:00Z', '2027-01-01 00:30'],
    ['just after the clocks go forward', '2026-03-29T01:30:00Z', '2026-03-29 03:30'],
  ])('stores the time of the hut %s', (_, utc, local) => {
    at(utc);
    const dao = fakeDao(storedHike({ departure_time: '2026-01-01 00:00', expected_return: '2026-01-01 01:00' }));
    createHikeService(dao).complete(3, marco);
    expect(dao.confirmReturn).toHaveBeenCalledWith(3, 7, local);
  });
});
