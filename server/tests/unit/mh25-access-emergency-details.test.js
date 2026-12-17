// MH-25 Access emergency details — unit tests (overdue check, hike and auth services with a fake DAO)
import { describe, it, expect, vi, afterEach } from 'vitest';

import { isPastExpectedReturn } from '../../domain/hikeStatus.js';
import { createAuthService } from '../../services/authService.js';
import { createHikeService } from '../../services/hikeService.js';
import { ConflictError, ForbiddenError, NotFoundError, ValidationError } from '../../errors.js';

const warden = { uID: 9, role: 'warden' };
const NOW = Date.parse('2026-12-01T15:00:00Z');

const details = (extra = {}) => ({
  hID: 17,
  uID: 7,
  destination: 'Chiaretto Lake',
  route: 'East ridge',
  departure_time: '2026-12-01 08:00',
  expected_return: '2026-12-01 15:00',
  returned_at: null,
  created_at: '2026-11-30 18:00:00',
  hiker: { uID: 7, name: 'Marco Bianchi', email: 'marco@mail.it', phone: '3332220000' },
  waypoints: [{ position: 1, name: 'Old Bridge' }],
  party_size: 4,
  participants: [{ position: 1, name: 'Sara Verdi', phone: '3331112222' }, { position: 2, name: 'Luca Neri' }],
  ...extra,
});

function open(hike, user = warden) {
  const dao = { emergencyDetails: vi.fn(() => hike) };
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(NOW);
  return { dao, run: () => createHikeService(dao).emergencyDetails(17, user) };
}

afterEach(() => {
  vi.useRealTimers();
});

describe('isPastExpectedReturn', () => {
  it('is true only once the expected return has passed, in hut time', () => {
    expect(isPastExpectedReturn('2026-12-01 15:59', NOW)).toBe(true);
    expect(isPastExpectedReturn('2026-12-01 16:00', NOW)).toBe(false);
    expect(isPastExpectedReturn('2026-12-01 16:01', NOW)).toBe(false);
  });

  it('uses the current time by default', () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(NOW);
    expect(isPastExpectedReturn('2026-12-01 15:59')).toBe(true);
    expect(isPastExpectedReturn('2026-12-01 16:00')).toBe(false);
  });
});

describe('hikeService.emergencyDetails', () => {
  it('gives the warden what the rescue services need about an overdue hike', () => {
    const { dao, run } = open(details());
    expect(run()).toEqual({
      hID: 17,
      destination: 'Chiaretto Lake',
      route: 'East ridge',
      departure_time: '2026-12-01 08:00',
      expected_return: '2026-12-01 15:00',
      overdue: true,
      hiker: { uID: 7, name: 'Marco Bianchi', email: 'marco@mail.it', phone: '3332220000', notes: null },
      emergency_contact: null,
      waypoints: [{ position: 1, name: 'Old Bridge' }],
      party_size: 4,
      participants: [{ position: 1, name: 'Sara Verdi', phone: '3331112222' }, { position: 2, name: 'Luca Neri' }],
    });
    expect(dao.emergencyDetails).toHaveBeenCalledWith(17);
  });

  it('a hiker without a phone has a null phone', () => {
    const { run } = open(details({ hiker: { uID: 7, name: 'Marco Bianchi', email: 'marco@mail.it' } }));
    expect(run().hiker.phone).toBeNull();
  });

  it('adds the notes and the emergency contact of the hiker, when given', () => {
    const { run } = open(details({
      hiker: { uID: 7, name: 'Marco Bianchi', email: 'marco@mail.it', phone: null, notes: 'Mountain guide' },
      emergency_contact: { name: 'Giulia Bianchi', phone: '3339990000' },
    }));
    expect(run()).toMatchObject({
      hiker: { notes: 'Mountain guide' },
      emergency_contact: { name: 'Giulia Bianchi', phone: '3339990000' },
    });
  });

  it('keeps an unknown party and an empty list of waypoints', () => {
    const { run } = open(details({ party_size: null, participants: [], waypoints: [] }));
    expect(run()).toMatchObject({ party_size: null, participants: [], waypoints: [] });
  });

  it('only the warden can see the emergency details', () => {
    for (const user of [{ uID: 1, role: 'employee' }, { uID: 7, role: 'hiker' }, null]) {
      const { dao, run } = open(details(), user);
      expect(run).toThrow(ForbiddenError);
      expect(dao.emergencyDetails).not.toHaveBeenCalled();
    }
  });

  it('fails as not found for an unknown hike', () => {
    expect(open(undefined).run).toThrow(NotFoundError);
  });

  it.each([
    ['a hike whose hiker has returned', { returned_at: '2026-12-01 15:30' }],
    ['a hike at its expected return', { expected_return: '2026-12-01 16:00' }],
    ['a hike not yet due back', { expected_return: '2026-12-01 18:00' }],
  ])('refuses %s', (_, extra) => {
    const { run } = open(details(extra));
    expect(run).toThrow(ConflictError);
    expect(run).toThrow('Emergency details are only available for overdue hikes');
  });
});

describe('authService.register — optional notes and emergency contact', () => {
  const register = optional => {
    const dao = { insert: vi.fn(() => 7), findById: vi.fn(() => ({ uID: 7, role: 'hiker' })) };
    const run = () => createAuthService(dao).register({
      name: 'Marco Bianchi', email: 'marco@mail.it', phone: '3332220000', password: 'password123', ...optional,
    });
    return { dao, run };
  };
  const saved = optional => {
    const { dao, run } = register(optional);
    run();
    const { notes, emergencyContactName, emergencyContactPhone } = dao.insert.mock.calls[0][0];
    return [notes, emergencyContactName, emergencyContactPhone];
  };

  it('saves them without the surrounding spaces', () => {
    expect(saved({
      notes: ' Mountain guide ', emergency_contact_name: ' Giulia ', emergency_contact_phone: ' 3339990000 ',
    })).toEqual(['Mountain guide', 'Giulia', '3339990000']);
  });

  it.each([
    ['missing', {}],
    ['null', { notes: null, emergency_contact_name: null, emergency_contact_phone: null }],
    ['blank', { notes: ' ', emergency_contact_name: '', emergency_contact_phone: '  ' }],
  ])('saves nothing when they are %s', (_, optional) => {
    expect(saved(optional)).toEqual([null, null, null]);
  });

  it.each([
    ['a contact without a phone', { emergency_contact_name: 'Giulia' }, 'both a name and a phone'],
    ['a contact without a name', { emergency_contact_name: ' ', emergency_contact_phone: '333' }, 'both a name and a phone'],
    ['notes that are not text', { notes: 5 }, 'notes must be a string'],
    ['notes that are too long', { notes: 'x'.repeat(501) }, 'notes must be at most 500 characters'],
  ])('refuses %s', (_, optional, message) => {
    const { dao, run } = register(optional);
    expect(run).toThrow(ValidationError);
    expect(run).toThrow(message);
    expect(dao.insert).not.toHaveBeenCalled();
  });
});
