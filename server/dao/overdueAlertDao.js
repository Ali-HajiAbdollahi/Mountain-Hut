import { ValidationError } from '../errors.js';
import { slotTime } from '../domain/time.js';
import { transaction } from './transaction.js';

export function createOverdueAlertDao(db) {
  const find = db.prepare('SELECT expected_return, returned_at FROM hikes WHERE hID = ?');
  const insert = db.prepare(`INSERT INTO overdue_alerts (hID, threshold_hours, created_at)
    SELECT hID, ?, ? FROM hikes WHERE hID = ? AND returned_at IS NULL
    ON CONFLICT(hID, threshold_hours) DO NOTHING RETURNING *`);
  const candidates = db.prepare(`
    SELECT h.hID, h.expected_return FROM hikes h
    WHERE h.returned_at IS NULL
      AND NOT EXISTS (SELECT 1 FROM overdue_alerts a
        WHERE a.hID = h.hID AND a.threshold_hours = ?)
    ORDER BY h.expected_return, h.hID`);

  function validateClock(thresholdHours, nowMs) {
    if (![2, 3, 4, 5, 6].includes(thresholdHours) ||
        !Number.isFinite(nowMs) || !Number.isFinite(new Date(nowMs).getTime())) {
      throw new ValidationError('Invalid alert threshold or time');
    }
  }

  function isDue(expectedReturn, hours, nowMs) {
    return slotTime(expectedReturn).toMillis() + hours * 3600000 <= nowMs;
  }

  return {
    listDueCandidates(thresholdHours, nowMs = Date.now()) {
      validateClock(thresholdHours, nowMs);
      return candidates.all(thresholdHours)
        .filter(hike => isDue(hike.expected_return, thresholdHours, nowMs));
    },

    // Owns a synchronous BEGIN IMMEDIATE: caller must not wrap another transaction.
    createIfDue(hID, thresholdHours, nowMs = Date.now()) {
      validateClock(thresholdHours, nowMs);
      if (!Number.isSafeInteger(hID) || hID <= 0) {
        throw new ValidationError('Invalid hike ID');
      }
      return transaction(db, () => {
        const hike = find.get(hID);
        if (!hike || hike.returned_at !== null) return null;
        if (!isDue(hike.expected_return, thresholdHours, nowMs)) return null;
        return insert.get(thresholdHours, new Date(nowMs).toISOString(), hID) ?? null;
      });
    },
  };
}