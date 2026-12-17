// MH-23 Register party members — unit tests (input validation + service with fake DAO)
import { describe, it, expect, vi } from 'vitest';
import { partyInput } from '../../domain/partyInput.js';
import { hikeInput } from '../../domain/hikeInput.js';
import { createHikeService } from '../../services/hikeService.js';
import { ForbiddenError, NotFoundError, ValidationError } from '../../errors.js';

// 1 Dec 2026, 08:00 Europe/Rome
const NOW = new Date('2026-12-01T07:00:00Z').getTime();

const hike = {
  destination: 'Chiaretto Lake',
  route: 'Via the east ridge',
  departure_time: '2026-12-01 09:00',
  expected_return: '2026-12-01 17:30',
};

const people = (...names) => names.map(name => ({ name }));

describe('partyInput', () => {
  it('returns undefined when no participants are given (the party is optional)', () => {
    expect(partyInput(undefined)).toBeUndefined();
  });

  it('keeps the participants in the order given and trims their names', () => {
    expect(partyInput(people('  Marco Bianchi ', 'Sara Verdi', ' Luca Neri')))
      .toEqual(people('Marco Bianchi', 'Sara Verdi', 'Luca Neri'));
  });

  it('accepts partial details: a single participant is enough', () => {
    expect(partyInput(people('Marco Bianchi'))).toEqual(people('Marco Bianchi'));
  });

  it('accepts two participants with the same name', () => {
    expect(partyInput(people('Luca', 'Luca'))).toEqual(people('Luca', 'Luca'));
  });

  it('accepts up to 100 participants and names up to 200 characters', () => {
    const hundred = Array.from({ length: 100 }, (_, i) => ({ name: `Hiker ${i + 1}` }));
    expect(partyInput(hundred)).toHaveLength(100);
    expect(partyInput([{ name: 'a'.repeat(200) }])[0].name).toHaveLength(200);
  });

  it.each([
    ['an empty list', []],
    ['more than 100 participants', Array.from({ length: 101 }, () => ({ name: 'Hiker' }))],
    ['a string instead of a list', 'Marco, Sara'],
    ['an object instead of a list', { name: 'Marco' }],
    ['null', null],
  ])('rejects %s', (_, value) => {
    expect(() => partyInput(value)).toThrow('participants must contain 1 to 100 people');
  });

  it.each([
    ['a missing name', [{}]],
    ['an empty name', [{ name: '' }]],
    ['a blank name', [{ name: '   ' }]],
    ['a name that is not a string', [{ name: 42 }]],
    ['a name longer than 200 characters', [{ name: 'a'.repeat(201) }]],
  ])('rejects a participant with %s', (_, value) => {
    expect(() => partyInput(value)).toThrow('Participant name must contain 1 to 200 characters');
  });

  it('rejects a whole list when only one participant is invalid', () => {
    expect(() => partyInput([{ name: 'Marco' }, { name: ' ' }])).toThrow(ValidationError);
  });

  it.each([
    ['an unexpected field', [{ name: 'Marco', notes: 'hello' }]],
    ['a participant that is not an object', ['Marco']],
    ['a participant that is null', [null]],
  ])('rejects %s', (_, value) => {
    expect(() => partyInput(value)).toThrow(ValidationError);
  });

  it('trims optional phone numbers and omits blank or null values', () => {
    expect(partyInput([{ name: ' Marco ', phone: ' 123 ' }, { name: 'Sara', phone: '  ' },
      { name: 'Luca', phone: null }])).toEqual([{ name: 'Marco', phone: '123' }, ...people('Sara', 'Luca')]);
  });

  it.each([123, 'x'.repeat(51)])('rejects invalid phone %j', phone => {
    expect(() => partyInput([{ name: 'Marco', phone }])).toThrow(ValidationError);
  });
});

describe('hikeInput with participants', () => {
  it('passes the validated participants on with the hike', () => {
    const input = hikeInput({ ...hike, participants: people(' Marco ', 'Sara') }, NOW);
    expect(input.participants).toEqual(people('Marco', 'Sara'));
    expect(input.destination).toBe('Chiaretto Lake');
  });

  it('leaves the participants undefined when they are not given', () => {
    expect(hikeInput(hike, NOW).participants).toBeUndefined();
  });

  it('accepts a separate party size and derives it for older clients', () => {
    expect(hikeInput({ ...hike, party_size: 5, participants: people('Marco', 'Sara') }, NOW).party_size).toBe(5);
    expect(hikeInput({ ...hike, party_size: 5 }, NOW).party_size).toBe(5);
    expect(hikeInput({ ...hike, participants: people('Marco') }, NOW).party_size).toBe(1);
    expect(hikeInput(hike, NOW).party_size).toBeUndefined();
  });

  it.each([0, 101, 1.5, '2', null])('rejects invalid party size %j', party_size => {
    expect(() => hikeInput({ ...hike, party_size }, NOW)).toThrow(ValidationError);
  });

  it('rejects more participants than the stated size', () => {
    expect(() => hikeInput({ ...hike, party_size: 1, participants: people('Marco', 'Sara') }, NOW))
      .toThrow(ValidationError);
  });
  it('rejects invalid participants', () => {
    expect(() => hikeInput({ ...hike, participants: [] }, NOW)).toThrow(ValidationError);
  });
});

describe('hikeService.create with participants', () => {
  const marco = { uID: 7, role: 'hiker' };

  function fakeDao() {
    return {
      createWithParty: vi.fn(() => ({ hID: 1 })),
      atomic: vi.fn(action => action()),
      insert: vi.fn(() => 2),
      addWaypoints: vi.fn(),
      find: vi.fn(hID => ({ hID })),
    };
  }

  it('saves hike, waypoints and participants together', () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(NOW);
    const dao = fakeDao();
    const result = createHikeService(dao).create(
      { ...hike, waypoints: [{ name: 'Viso Mozzo' }], participants: people('Marco', 'Sara') }, marco);
    expect(result).toEqual({ hID: 1 });
    expect(dao.createWithParty).toHaveBeenCalledWith(
      { uID: 7, ...hike, party_size: 2 }, [{ name: 'Viso Mozzo' }], people('Marco', 'Sara'));
    expect(dao.insert).not.toHaveBeenCalled();
    vi.useRealTimers();
  });

  it('registers the hike without a party when no participants are given', () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(NOW);
    const dao = fakeDao();
    createHikeService(dao).create(hike, marco);
    expect(dao.createWithParty).not.toHaveBeenCalled();
    expect(dao.insert).toHaveBeenCalledWith({ uID: 7, ...hike });
    vi.useRealTimers();
  });

  it('saves nothing when a participant is invalid', () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(NOW);
    const dao = fakeDao();
    expect(() => createHikeService(dao).create({ ...hike, participants: [{ name: '' }] }, marco))
      .toThrow(ValidationError);
    expect(dao.createWithParty).not.toHaveBeenCalled();
    expect(dao.insert).not.toHaveBeenCalled();
    vi.useRealTimers();
  });

  it('does not let an employee register a party', () => {
    const dao = fakeDao();
    expect(() => createHikeService(dao).create(
      { ...hike, participants: people('Marco') }, { uID: 1, role: 'employee' })).toThrow(ForbiddenError);
    expect(dao.createWithParty).not.toHaveBeenCalled();
  });
});

describe('hikeService.details (reading the party)', () => {
  const stored = { hID: 3, uID: 7, participants: people('Marco'), party_size: 1 };
  const dao = { find: vi.fn(hID => (hID === 3 ? stored : undefined)) };
  const service = createHikeService(dao);

  it('returns the hike with its party to its owner', () => {
    expect(service.details(3, { uID: 7, role: 'hiker' })).toBe(stored);
  });

  it('returns the hike with its party to an employee', () => {
    expect(service.details(3, { uID: 1, role: 'employee' })).toBe(stored);
  });

  it('hides the hike of another hiker', () => {
    expect(() => service.details(3, { uID: 8, role: 'hiker' })).toThrow(NotFoundError);
  });

  it('answers not found for a hike that does not exist', () => {
    expect(() => service.details(99, { uID: 1, role: 'employee' })).toThrow(NotFoundError);
  });
});

describe('partyInput with surnames', () => {
  it('joins name and surname into the full name', () => {
    expect(partyInput([{ name: ' Anna ', surname: ' Rossi ', phone: '123' }]))
      .toEqual([{ name: 'Anna Rossi', phone: '123' }]);
  });

  it.each([['blank', '  '], ['not a string', 42]])('rejects a surname that is %s', (_, surname) => {
    expect(() => partyInput([{ name: 'Anna', surname }])).toThrow('Participant surname must be a non-empty string');
  });

  it('rejects a full name longer than 200 characters', () => {
    expect(() => partyInput([{ name: 'a'.repeat(150), surname: 'b'.repeat(50) }]))
      .toThrow('Full name exceeds 200 characters');
  });
});
