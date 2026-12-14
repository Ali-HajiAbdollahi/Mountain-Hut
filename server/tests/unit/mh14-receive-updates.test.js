// MH-14 Receive updates — unit tests (change summary, email templates, staff notification)
import { describe, it, expect, vi } from 'vitest';

import { buildChangeSummary } from '../../domain/bookingChangeSummary.js';
import { bookingUpdated, formatRequirement, formatTables } from '../../mail/bookingUpdated.js';
import { staffBookingUpdated } from '../../mail/staffBookingUpdated.js';
import { bookingCancelled } from '../../mail/bookingCancelled.js';
import { notifyStaffChange } from '../../services/staffNotificationService.js';

const vegan = { rID: 1, n_people: 1, description: 'Vegan', allergy: false };
const nuts = { rID: 2, n_people: null, description: 'Nuts', allergy: true };

const booking = (extra = {}) => ({
  bID: 5,
  tsID: 3,
  uID: 7,
  reference: 'MH-5',
  status: 'active',
  n_people: 4,
  start_time: '2026-12-05 12:00',
  end_time: '2026-12-05 13:00',
  tables: [{ table_no: 1, seats: 4 }],
  requirements: [vegan],
  cancel_reason: null,
  ...extra,
});

describe('buildChangeSummary', () => {
  it('is empty when nothing the hiker cares about has changed', () => {
    const saved = booking({ updated_at: '2026-12-01 08:00:00', requirements: [{ ...vegan, rID: 9 }] });
    expect(buildChangeSummary(booking(), saved)).toEqual({});
  });

  it('describes a move to another meal', () => {
    const saved = booking({ tsID: 8, start_time: '2026-12-06 19:00', end_time: '2026-12-06 20:30' });
    expect(buildChangeSummary(booking(), saved)).toEqual({
      date: { before: '2026-12-05', after: '2026-12-06' },
      slot: { before: { tsID: 3, start: '12:00', end: '13:00' }, after: { tsID: 8, start: '19:00', end: '20:30' } },
    });
  });

  it('describes a new party size and new tables, in table order', () => {
    const saved = booking({ n_people: 6, tables: [{ table_no: 3, seats: 4 }, { table_no: 2, seats: 2 }] });
    expect(buildChangeSummary(booking(), saved)).toEqual({
      partySize: { before: 4, after: 6 },
      tables: {
        before: [{ table_no: 1, seats: 4 }],
        after: [{ table_no: 2, seats: 2 }, { table_no: 3, seats: 4 }],
      },
    });
  });

  it('lists the requirements removed and added, ignoring ids and order', () => {
    const original = booking({ requirements: [vegan, nuts] });
    const saved = booking({ requirements: [{ ...nuts, rID: 7 }, { rID: 8, n_people: 2, description: 'Gluten', allergy: true }] });
    expect(buildChangeSummary(original, saved)).toEqual({
      requirements: {
        removed: [{ description: 'Vegan', n_people: 1, allergy: false }],
        added: [{ description: 'Gluten', n_people: 2, allergy: true }],
      },
    });
  });

  it('counts the same requirement written more than once', () => {
    const row = { description: 'Vegan', allergy: false };
    const changes = buildChangeSummary(booking({ requirements: [row] }), booking({ requirements: [row, row, row] }));
    expect(changes.requirements).toEqual({
      removed: [],
      added: [{ description: 'Vegan', n_people: null, allergy: false }, { description: 'Vegan', n_people: null, allergy: false }],
    });
  });
});

describe('email helpers', () => {
  it('formatTables names each table with its seats, or says none is assigned', () => {
    expect(formatTables([{ table_no: 1, seats: 1 }, { table_no: 2, seats: 3 }])).toBe('Table 1 (1 seat), Table 2 (3 seats)');
    expect(formatTables([])).toBe('Not assigned');
  });

  it('formatRequirement marks allergies and unspecified counts', () => {
    expect(formatRequirement(nuts)).toBe('ALLERGY — People: not specified: Nuts');
    expect(formatRequirement(vegan)).toBe('People: 1: Vegan');
  });

  it('a change made by the hiker keeps the MH-06 wording', () => {
    const text = bookingUpdated(booking()).text;
    expect(text.split('\n')[0]).toBe('Your reservation has been successfully updated. Here are your new booking details:');
    expect(text).not.toContain('The hut staff');
  });

  it('a change made by the staff explains what changed before the current details', () => {
    const lines = bookingUpdated(booking(), ['New tables: Table 2 (4 seats)']).text.split('\n');
    expect(lines.slice(0, 4)).toEqual([
      'The hut staff updated your reservation.',
      'New tables: Table 2 (4 seats)',
      'Your current booking details:',
      'Reference: MH-5',
    ]);
  });
});

describe('staffBookingUpdated', () => {
  const linesOf = (original, saved) =>
    staffBookingUpdated(original, saved, buildChangeSummary(original, saved)).text.split('\n');

  it('shows the previous and the new meal of a transfer', () => {
    const saved = booking({ tsID: 8, start_time: '2026-12-06 19:00', end_time: '2026-12-06 20:30' });
    expect(linesOf(booking(), saved)).toEqual(expect.arrayContaining([
      'Previous meal: 2026-12-05 12:00 - 13:00 (Europe/Rome)',
      'New meal: 2026-12-06 19:00 - 20:30 (Europe/Rome)',
    ]));
  });

  it('shows the new party size together with the old and new tables', () => {
    const saved = booking({ n_people: 6, tables: [{ table_no: 2, seats: 6 }] });
    expect(linesOf(booking(), saved)).toEqual(expect.arrayContaining([
      'Party size changed from 4 to 6.',
      'Previous tables: Table 1 (4 seats)',
      'New tables: Table 2 (6 seats)',
    ]));
  });

  it('shows new tables without a party size line when the size is the same', () => {
    const lines = linesOf(booking(), booking({ tables: [{ table_no: 2, seats: 4 }] }));
    expect(lines).toContain('New tables: Table 2 (4 seats)');
    expect(lines.some(l => l.startsWith('Party size changed'))).toBe(false);
  });

  it('lists the removed and the added requirements', () => {
    expect(linesOf(booking(), booking({ requirements: [nuts] }))).toEqual(expect.arrayContaining([
      'Removed requirement: People: 1: Vegan',
      'Added requirement: ALLERGY — People: not specified: Nuts',
    ]));
  });

  it('has the subject of an updated booking', () => {
    const saved = booking({ requirements: [] });
    expect(staffBookingUpdated(booking(), saved, buildChangeSummary(booking(), saved)).subject)
      .toBe('Mountain Hut: Your Booking has been Updated (Ref: MH-5)');
  });
});

describe('bookingCancelled', () => {
  it('names the reservation, the meal and the reason', () => {
    expect(bookingCancelled(booking(), booking({ status: 'cancelled', cancel_reason: 'Kitchen closed' }))).toEqual({
      subject: 'Mountain Hut: reservation cancelled (MH-5)',
      text: 'The hut has cancelled your reservation.\nReference: MH-5\nMeal: 2026-12-05 12:00 (Europe/Rome)\nReason: Kitchen closed',
    });
  });

  it('leaves out a missing reason', () => {
    expect(bookingCancelled(booking(), booking({ status: 'cancelled' })).text).not.toContain('Reason');
  });
});

describe('notifyStaffChange', () => {
  const service = (email = 'marco@mail.it') => ({ recipient: vi.fn(() => email) });
  const mail = () => ({ send: vi.fn(async () => ({ status: 'accepted' })) });

  it('emails the booking holder what the staff changed', async () => {
    const m = mail();
    const saved = booking({ requirements: [] });
    expect(await notifyStaffChange(m, service(' marco@mail.it '), { original: booking(), saved }))
      .toEqual({ status: 'accepted' });
    expect(m.send).toHaveBeenCalledWith('marco@mail.it',
      staffBookingUpdated(booking(), saved, buildChangeSummary(booking(), saved)));
  });

  it('emails the cancellation', async () => {
    const m = mail();
    const saved = booking({ status: 'cancelled', cancel_reason: 'Kitchen closed', tables: [] });
    await notifyStaffChange(m, service(), { original: booking(), saved });
    expect(m.send).toHaveBeenCalledWith('marco@mail.it', bookingCancelled(booking(), saved));
  });

  it('sends nothing when no value has changed', async () => {
    const m = mail();
    const s = service();
    expect(await notifyStaffChange(m, s, { original: booking(), saved: booking() }))
      .toEqual({ status: 'skipped', reason: 'no_changes' });
    expect(s.recipient).not.toHaveBeenCalled();
    expect(m.send).not.toHaveBeenCalled();
  });

  it('sends nothing about a booking that was already cancelled', async () => {
    const m = mail();
    const original = booking({ status: 'cancelled' });
    expect(await notifyStaffChange(m, service(), { original, saved: original })).toEqual({ status: 'skipped' });
    expect(m.send).not.toHaveBeenCalled();
  });

  it.each([[null], ['   ']])('skips a booking holder without an email address (%j)', async email => {
    const m = mail();
    expect(await notifyStaffChange(m, service(email), { original: booking(), saved: booking({ n_people: 2 }) }))
      .toEqual({ status: 'skipped' });
    expect(m.send).not.toHaveBeenCalled();
  });

  it('reports that emails are disabled', async () => {
    expect(await notifyStaffChange(undefined, service(), { original: booking(), saved: booking({ n_people: 2 }) }))
      .toEqual({ status: 'disabled' });
  });

  it('a delivery error does not undo the change', async () => {
    const m = { send: vi.fn(async () => { throw new Error('SMTP down'); }) };
    expect(await notifyStaffChange(m, service(), { original: booking(), saved: booking({ n_people: 2 }) }))
      .toEqual({ status: 'failed' });
  });
});
