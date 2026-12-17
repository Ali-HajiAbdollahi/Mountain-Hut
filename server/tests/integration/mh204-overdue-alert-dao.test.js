// MH-204: exercise the real DAO against the project's SQLite schema.
import { readFileSync } from 'node:fs';
import { beforeEach, afterEach, describe, it, expect, vi } from 'vitest';
import { openDb } from '../../db.js';
import { createOverdueAlertDao } from '../../dao/overdueAlertDao.js';
import { ValidationError } from '../../errors.js';

const schema = readFileSync(new URL('../../../database/schema.sql', import.meta.url), 'utf8');
const seed = readFileSync(new URL('../../../database/seed.sql', import.meta.url), 'utf8');
const NOW = Date.parse('2026-12-01T14:00:00+01:00');
let db;
let dao;

function addHike(expectedReturn = '2026-12-01 12:00', returnedAt = null) {
  return Number(db.prepare(`
    INSERT INTO hikes (uID, destination, route, departure_time, expected_return, returned_at)
    VALUES (2, 'Lake', 'Trail', '2026-12-01 08:00', ?, ?)
  `).run(expectedReturn, returnedAt).lastInsertRowid);
}

function alerts() {
  return db.prepare('SELECT * FROM overdue_alerts ORDER BY alert_id').all();
}

beforeEach(() => {
  db = openDb(':memory:');
  db.exec(schema);
  db.exec(seed);
  dao = createOverdueAlertDao(db);
});

afterEach(() => {
  vi.useRealTimers();
  db?.close();
});

describe('MH-204 overdue alert persistence', () => {
  it('creates an alert exactly at the threshold with a pending delivery state', () => {
    const hID = addHike();
    expect(dao.createIfDue(hID, 2, NOW - 1)).toBeNull();
    expect(alerts()).toEqual([]);
    const alert = dao.createIfDue(hID, 2, NOW);
    expect(alert).toMatchObject({
      hID, threshold_hours: 2, created_at: new Date(NOW).toISOString(),
      email_state: 'pending', attempts: 0, sent_at: null,
    });
    expect(alerts()).toEqual([alert]);
  });

  it('preserves the original alert when the same threshold is retried', () => {
    const hID = addHike();
    const first = dao.createIfDue(hID, 2, NOW);
    expect(dao.createIfDue(hID, 2, NOW + 60000)).toBeNull();
    expect(alerts()).toEqual([first]);
  });

  it('stores each supported threshold independently', () => {
    const hID = addHike();
    for (const hours of [2, 3, 4, 5, 6]) {
      expect(dao.createIfDue(hID, hours, NOW + 4 * 3600000).threshold_hours).toBe(hours);
    }
    expect(alerts()).toHaveLength(5);
  });

  it('ignores nonexistent and completed hikes', () => {
    const hID = addHike('2026-12-01 12:00', '2026-12-01 13:00');
    expect(dao.createIfDue(999999, 2, NOW)).toBeNull();
    expect(dao.createIfDue(hID, 2, NOW)).toBeNull();
    expect(alerts()).toEqual([]);
  });

  it('rechecks completion after a candidate list has been read', () => {
    const hID = addHike();
    expect(dao.listDueCandidates(2, NOW).map(hike => hike.hID)).toContain(hID);
    db.prepare('UPDATE hikes SET returned_at = ? WHERE hID = ?').run('2026-12-01 14:00', hID);
    expect(dao.createIfDue(hID, 2, NOW)).toBeNull();
    expect(alerts()).toEqual([]);
  });

  it('uses the server clock when no timestamp argument is supplied', () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(NOW);
    const hID = addHike();
    expect(dao.listDueCandidates(2).map(hike => hike.hID)).toContain(hID);
    expect(dao.createIfDue(hID, 2).created_at).toBe(new Date(NOW).toISOString());
  });

  it('interprets summer return times in Europe/Rome', () => {
    const hID = addHike('2027-07-01 12:00');
    const threshold = Date.parse('2027-07-01T14:00:00+02:00');
    expect(dao.createIfDue(hID, 2, threshold - 1)).toBeNull();
    expect(dao.createIfDue(hID, 2, threshold)).toMatchObject({ hID });
  });

  it('rolls back a failed insert and allows a later retry', () => {
    const hID = addHike();
    db.exec(`CREATE TRIGGER reject_alert BEFORE INSERT ON overdue_alerts
      BEGIN SELECT RAISE(ABORT, 'simulated storage failure'); END;`);
    expect(() => dao.createIfDue(hID, 2, NOW)).toThrow('simulated storage failure');
    expect(alerts()).toEqual([]);
    db.exec('DROP TRIGGER reject_alert');
    expect(dao.createIfDue(hID, 2, NOW)).toMatchObject({ hID });
  });
});

describe('MH-204 candidate selection', () => {
  it('returns an empty list when there are no eligible hikes', () => {
    expect(dao.listDueCandidates(2, NOW)).toEqual([]);
  });

  it('orders candidates by return time and ID and excludes completed, recent and alerted hikes', () => {
    const later = addHike();
    const earlier = addHike('2026-12-01 11:00');
    const sameTime = addHike();
    addHike('2026-12-01 12:01');
    addHike('2026-12-01 11:00', '2026-12-01 13:00');
    const alerted = addHike();
    dao.createIfDue(alerted, 2, NOW);
    expect(dao.listDueCandidates(2, NOW)).toEqual([
      { hID: earlier, expected_return: '2026-12-01 11:00' },
      { hID: later, expected_return: '2026-12-01 12:00' },
      { hID: sameTime, expected_return: '2026-12-01 12:00' },
    ]);
    expect(dao.listDueCandidates(3, NOW + 3600000).map(hike => hike.hID)).toContain(alerted);
  });
});

describe('MH-204 argument validation', () => {
  it.each([0, -1, 1.5, '1', null, NaN, Infinity, Number.MAX_SAFE_INTEGER + 1])(
    'rejects invalid hike ID %s', id => {
      expect(() => dao.createIfDue(id, 2, NOW)).toThrow(ValidationError);
      expect(alerts()).toEqual([]);
    },
  );

  it.each([1, 7, 2.5, '2', null, NaN])('rejects invalid threshold %s', hours => {
    expect(() => dao.createIfDue(1, hours, NOW)).toThrow(ValidationError);
    expect(() => dao.listDueCandidates(hours, NOW)).toThrow(ValidationError);
    expect(alerts()).toEqual([]);
  });

  it.each([NaN, Infinity, -Infinity, 1e20, '2026-12-01', null])(
    'rejects invalid clock %s', now => {
      expect(() => dao.createIfDue(1, 2, now)).toThrow(ValidationError);
      expect(() => dao.listDueCandidates(2, now)).toThrow(ValidationError);
      expect(alerts()).toEqual([]);
    },
  );
});
