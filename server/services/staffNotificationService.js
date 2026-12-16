import { buildChangeSummary } from '../domain/bookingChangeSummary.js';
import { bookingCancelled } from '../mail/bookingCancelled.js';
import { staffBookingUpdated } from '../mail/staffBookingUpdated.js';

// The caller provides both snapshots after commit. Never email the staff actor.
export async function notifyStaffChange(mail, service, { original, saved }) {
  try {
    if (original.status === 'cancelled') return { status: 'skipped' };
    const cancelled = saved.status === 'cancelled';
    const changes = cancelled ? null : buildChangeSummary(original, saved);
    if (!cancelled && Object.keys(changes).length === 0) {
      return { status: 'skipped', reason: 'no_changes' };
    }

    const to = service.recipient(saved)?.trim();
    if (!to) return { status: 'skipped' };
    if (!mail) return { status: 'disabled' };
    const message = cancelled
      ? bookingCancelled(original, saved)
      : staffBookingUpdated(original, saved, changes);
    return await mail.send(to, message);
  } catch {
    // The database has committed. Do not retry the mutation or log personal data.
    return { status: 'failed' };
  }
}
