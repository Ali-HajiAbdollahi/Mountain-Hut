import { hikerReturned } from '../mail/hikerReturned.js';
import { overdueHikeAlert } from '../mail/overdueHikeAlert.js';

const THRESHOLD_HOURS = [2, 3, 4, 5, 6];
const RETRY_DELAYS_MINUTES = [1, 5, 15, 30];
const MAX_EMAILS_PER_CHECK = 20;

export function generateDueAlerts(alertDao, nowMs = Date.now()) {
  const createdAlerts = [];

  for (const hours of THRESHOLD_HOURS) {
    const candidates = alertDao.listDueCandidates(hours, nowMs);

    for (const { hID } of candidates) {
      const alert = alertDao.createIfDue(hID, hours, nowMs);
      if (alert !== null) {
        createdAlerts.push(alert);
      }
    }
  }

  return createdAlerts;
}

export async function deliverDueAlertEmails(
  { alertDao, hikeDao, mail, config },
  { clock = Date.now, signal } = {},
) {
  if (!config.emailEnabled) return;

  for (let i = 0; i < MAX_EMAILS_PER_CHECK && !signal?.aborted; i++) {
    const nowMs = clock();
    const claim = alertDao.claimNextEmail({
      now: new Date(nowMs).toISOString(),
      expiredBefore: new Date(nowMs - config.claimLeaseMs).toISOString(),
      maxAttempts: RETRY_DELAYS_MINUTES.length + 1,
    });
    if (!claim) return;

    const isReturn = claim.resolution_id !== undefined;
    const hike = isReturn ? alertDao.resolutions.read(claim) : alertDao.getOpenHikeForEmail(claim);
    if (!hike) {
      alertDao.finishEmail(claim, { state: 'cancelled' });
      continue;
    }

    let notification;
    let error;
    try {
      const message = isReturn
        ? hikerReturned(hike)
        : overdueHikeAlert(hike, claim.threshold_hours, hikeDao.readParty(hike.hID));
      notification = await mail.send(config.recipient, message);
    } catch {
      error = 'Unable to prepare or send hike notification';
    }

    if (notification?.status === 'accepted') {
      alertDao.finishEmail(claim, { state: 'sent', sentAt: new Date(clock()).toISOString() });
      continue;
    }

    const delay = RETRY_DELAYS_MINUTES[claim.attempts - 1];
    alertDao.finishEmail(claim, {
      state: 'failed',
      nextAttemptAt: delay === undefined ? null : new Date(clock() + delay * 60_000).toISOString(),
      error: error ?? (notification?.status === 'disabled' ? 'Mail transport disabled' : 'Mail delivery failed'),
    });
  }
}