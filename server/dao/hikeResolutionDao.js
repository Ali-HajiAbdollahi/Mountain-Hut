// Return notices have their own cursor. They never reopen an overdue alert.
export function createHikeResolutionDao(db) {
  const page = db.prepare(`
    SELECT r.resolution_id, 'hiker_returned' AS type, h.hID, h.returned_at,
           h.destination, u.name AS hiker_name
    FROM hike_resolutions r JOIN hikes h ON h.hID = r.hID
    JOIN users u ON u.uID = h.uID
    WHERE r.resolution_id > ? AND NOT EXISTS (
      SELECT 1 FROM hike_resolution_acks ack
      WHERE ack.resolution_id = r.resolution_id AND ack.uID = ?
    ) ORDER BY r.resolution_id LIMIT 51`);
  const ack = db.prepare(`
    INSERT INTO hike_resolution_acks(resolution_id, uID)
    SELECT resolution_id, ? FROM hike_resolutions WHERE resolution_id = ?
    ON CONFLICT(resolution_id, uID) DO NOTHING`);
  const exists = db.prepare('SELECT 1 FROM hike_resolutions WHERE resolution_id = ?');
  const claim = db.prepare(`
    UPDATE hike_resolutions SET email_state = 'sending', attempts = attempts + 1,
      claimed_at = ?, next_attempt_at = NULL
    WHERE resolution_id = (
      SELECT r.resolution_id FROM hike_resolutions r
      WHERE EXISTS (SELECT 1 FROM overdue_alerts a
        WHERE a.hID = r.hID AND a.email_state = 'sent')
      AND attempts < ? AND
        (email_state = 'pending' OR (email_state = 'failed' AND next_attempt_at <= ?)
         OR (email_state = 'sending' AND claimed_at <= ?))
      ORDER BY resolution_id LIMIT 1
    ) RETURNING resolution_id, attempts, claimed_at`);
  const expire = db.prepare(`
    UPDATE hike_resolutions SET email_state = 'failed', claimed_at = NULL,
      last_error = 'Final delivery lease expired'
    WHERE email_state = 'sending' AND claimed_at <= ? AND attempts >= ?`);
  const read = db.prepare(`
    SELECT h.hID, h.destination, h.returned_at, u.name AS hiker_name
    FROM hike_resolutions r JOIN hikes h ON r.hID = h.hID JOIN users u ON h.uID = u.uID
    WHERE r.resolution_id = ? AND r.attempts = ? AND r.claimed_at = ?
      AND r.email_state = 'sending' AND h.returned_at IS NOT NULL`);
  const finish = db.prepare(`
    UPDATE hike_resolutions SET email_state = ?, next_attempt_at = ?, sent_at = ?,
      last_error = ?, claimed_at = NULL
    WHERE resolution_id = ? AND attempts = ? AND claimed_at = ? AND email_state = 'sending'`);

  return {
    list(employeeId, after) {
      const rows = page.all(after, employeeId);
      const resolutions = rows.slice(0, 50);
      return {
        resolutions,
        nextCursor: resolutions.at(-1)?.resolution_id ?? after,
        hasMore: rows.length > 50,
      };
    },
    acknowledge(id, employeeId) {
      ack.run(employeeId, id);
      return Boolean(exists.get(id));
    },
    claim(now, expiredBefore, maxAttempts) {
      expire.run(expiredBefore, maxAttempts);
      return claim.get(now, maxAttempts, now, expiredBefore);
    },
    read(job) {
      return read.get(job.resolution_id, job.attempts, job.claimed_at);
    },
    finish(job, state, nextAttemptAt, sentAt, error) {
      return finish.run(state, nextAttemptAt, sentAt, error,
        job.resolution_id, job.attempts, job.claimed_at).changes > 0;
    },
  };
}