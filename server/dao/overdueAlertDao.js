import { createHikeResolutionDao } from './hikeResolutionDao.js';
import { ValidationError } from '../errors.js';
import { slotTime } from '../domain/time.js';
import { transaction } from './transaction.js';

const ALERT_PAGE_SIZE = 50;

export function createOverdueAlertDao(db) {
  const resolutions = createHikeResolutionDao(db);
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
  const employeeAlerts = db.prepare(`
    SELECT a.alert_id, a.hID, a.threshold_hours, a.created_at,
      u.name AS hiker_name, h.destination, h.route, h.departure_time, h.expected_return
    FROM overdue_alerts AS a
    JOIN hikes AS h ON h.hID = a.hID
    JOIN users AS u ON u.uID = h.uID
    WHERE a.alert_id > ? AND h.returned_at IS NULL
      AND NOT EXISTS (
        SELECT 1 FROM overdue_alert_acknowledgements AS ack
        WHERE ack.alert_id = a.alert_id AND ack.uID = ?
      )
    ORDER BY a.alert_id
    LIMIT ?`);
  const alertExists = db.prepare('SELECT 1 FROM overdue_alerts WHERE alert_id = ?');
  const insertAcknowledgement = db.prepare(`
    INSERT INTO overdue_alert_acknowledgements (alert_id, uID, acknowledged_at)
    VALUES (?, ?, ?)
    ON CONFLICT(alert_id, uID) DO NOTHING`);
  const cancelClosedDeliveries = db.prepare(`
    UPDATE overdue_alerts AS a
    SET email_state = 'cancelled', claimed_at = NULL, next_attempt_at = NULL, last_error = NULL
    WHERE (email_state IN ('pending', 'failed') OR
           (email_state = 'sending' AND claimed_at <= ?))
      AND EXISTS (SELECT 1 FROM hikes AS h WHERE h.hID = a.hID AND h.returned_at IS NOT NULL)`);
  const expireExhaustedDeliveries = db.prepare(`
    UPDATE overdue_alerts
    SET email_state = 'failed', claimed_at = NULL, next_attempt_at = NULL,
      last_error = 'Email claim expired on final attempt'
    WHERE email_state = 'sending' AND claimed_at <= ? AND attempts >= ?`);
  const claimEmail = db.prepare(`
    UPDATE overdue_alerts
    SET email_state = 'sending', attempts = attempts + 1, claimed_at = ?, next_attempt_at = NULL
    WHERE alert_id = (
      SELECT a.alert_id
      FROM overdue_alerts AS a
      JOIN hikes AS h ON h.hID = a.hID
      WHERE h.returned_at IS NULL AND a.attempts < ?
        AND (a.email_state = 'pending'
          OR (a.email_state = 'failed' AND a.next_attempt_at <= ?)
          OR (a.email_state = 'sending' AND a.claimed_at <= ?))
      ORDER BY a.alert_id LIMIT 1
    )
    RETURNING alert_id, threshold_hours, attempts, claimed_at`);
  const emailHike = db.prepare(`
    SELECT h.hID, u.name AS hiker_name, h.destination, h.route, h.expected_return
    FROM overdue_alerts AS a
    JOIN hikes AS h ON h.hID = a.hID
    JOIN users AS u ON u.uID = h.uID
    WHERE a.alert_id = ? AND h.returned_at IS NULL
      AND a.email_state = 'sending' AND a.attempts = ? AND a.claimed_at = ?`);
  const finishEmail = db.prepare(`
    UPDATE overdue_alerts
    SET email_state = ?, next_attempt_at = ?, sent_at = ?, last_error = ?, claimed_at = NULL
    WHERE alert_id = ? AND email_state = 'sending' AND attempts = ? AND claimed_at = ?`);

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
    resolutions,

    claimNextEmail({ now, expiredBefore, maxAttempts }) {
      return transaction(db, () => {
        cancelClosedDeliveries.run(expiredBefore);
        expireExhaustedDeliveries.run(expiredBefore, maxAttempts);
        return resolutions.claim(now, expiredBefore, maxAttempts)
          ?? claimEmail.get(now, maxAttempts, now, expiredBefore) ?? null;
      });
    },

    getOpenHikeForEmail(claim) {
      return emailHike.get(claim.alert_id, claim.attempts, claim.claimed_at);
    },

    finishEmail(claim, { state, nextAttemptAt = null, sentAt = null, error = null }) {
      if (claim.resolution_id !== undefined) {
        return resolutions.finish(claim, state, nextAttemptAt, sentAt, error);
      }
      return finishEmail.run(
        state, nextAttemptAt, sentAt, error, claim.alert_id, claim.attempts, claim.claimed_at,
      ).changes > 0;
    },

    listForEmployee(employeeId, after = 0) {
      const rows = employeeAlerts.all(after, employeeId, ALERT_PAGE_SIZE + 1);
      const alerts = rows.slice(0, ALERT_PAGE_SIZE);
      return {
        alerts,
        nextCursor: alerts.at(-1)?.alert_id ?? after,
        hasMore: rows.length > ALERT_PAGE_SIZE,
      };
    },

    acknowledge(alertId, employeeId, nowMs = Date.now()) {
      return transaction(db, () => {
        if (!alertExists.get(alertId)) return false;
        insertAcknowledgement.run(alertId, employeeId, new Date(nowMs).toISOString());
        return true;
      });
    },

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