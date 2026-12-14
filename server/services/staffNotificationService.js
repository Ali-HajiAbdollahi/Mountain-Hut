import { bookingUpdated } from '../mail/bookingUpdated.js';

// The caller provides both snapshots after commit. Never email the staff actor.
export async function notifyStaffChange(mail, service, { original, saved }) {
  try {
    const to = service.recipient(saved);
    if (!to) return { status: 'skipped' };
    if (!mail) return { status: 'disabled' };
    if (saved.status === 'cancelled') {
      const lines = [
        'The hut has cancelled your reservation.',
        'Reference: ' + original.reference,
        'Meal: ' + original.start_time + ' (Europe/Rome)',
      ];
      if (saved.cancel_reason) lines.push('Reason: ' + saved.cancel_reason);
      return await mail.send(to, {
        subject: 'Mountain Hut: reservation cancelled (' + original.reference + ')',
        text: lines.join('\n'),
      });
    }
    return await mail.send(to, bookingUpdated(saved));
  } catch {
    // The database has committed. Do not retry the mutation or log personal data.
    return { status: 'failed' };
  }
}