// MH-13 Change a reservation — unit tests (staff input validation, staff change service, notification)
import { describe, it, expect, vi } from 'vitest';

import { requirementsInput, staffPatch } from '../../domain/staffBookingInput.js';
import { updateStaffReservation } from '../../services/staffReservationChange.js';
import { notifyStaffChange } from '../../services/staffNotificationService.js';
import { allocateTables } from '../../domain/allocateTables.js';
import { bookingUpdated } from '../../mail/bookingUpdated.js';
import { ForbiddenError, ValidationError } from '../../errors.js';

const NOW = Date.parse('2026-12-01T07:00:00Z');
const employee = { uID: 1, role: 'employee' };
const warden = { uID: 9, role: 'warden' };

const original = {
  bID: 5,
  tsID: 3,
  uID: 7,
  reference: 'MH-5',
  status: 'active',
  n_people: 4,
  start_time: '2026-12-05 12:00',
  end_time: '2026-12-05 13:00',
  tables: [{ table_no: 1, seats: 4 }],
  requirements: [{ rID: 1, n_people: 1, description: 'Vegan', allergy: false }],
};

const slotsWith = (start = '2026-12-06 19:00') => ({
  find: vi.fn(tsID => (tsID === 99 ? undefined : { tsID, start_time: start })),
  tables: vi.fn(() => [{ table_no: 1, seats: 4, free_seats: 4 }, { table_no: 2, seats: 6, free_seats: 6 }]),
});

const patch = (body, booking = original, slots = slotsWith()) => staffPatch(body, booking, slots, NOW);

describe('requirementsInput', () => {
  it('trims the descriptions and stores an unspecified count as null', () => {
    expect(requirementsInput([{ description: ' Vegan ', allergy: false }], 4))
      .toEqual([{ n_people: null, description: 'Vegan', allergy: false }]);
  });

  it.each([
    ['not a list', {}, 'requirements must be an array'],
    ['a blank description', [{ description: ' ', allergy: false }], 'Requirement description is required'],
    ['an allergy that is not a boolean', [{ description: 'Nuts', allergy: 'yes' }], 'allergy must be boolean'],
  ])('rejects %s', (_, rows, message) => {
    expect(() => requirementsInput(rows, 4)).toThrow(ValidationError);
    if (message) expect(() => requirementsInput(rows, 4)).toThrow(message);
  });
});

describe('staffPatch', () => {
  it('a new party size keeps the slot and asks for automatic seating', () => {
    expect(patch({ n_people: 5 })).toEqual({
      tsID: 3, n_people: 5, tables: null, reseat: true, requirements: undefined,
    });
  });

  it('new requirements alone do not move the party', () => {
    expect(patch({ requirements: [{ description: ' Nuts ', allergy: true, n_people: 2 }] })).toEqual({
      tsID: 3, n_people: 4, tables: null, reseat: false,
      requirements: [{ n_people: 2, description: 'Nuts', allergy: true }],
    });
  });

  it('an empty list of requirements clears them', () => {
    expect(patch({ requirements: [] }).requirements).toEqual([]);
  });

  it('explicit tables are kept in the order given', () => {
    expect(patch({ tables: [{ table_no: 2, seats: 3 }, { table_no: 1, seats: 1 }] })).toMatchObject({
      reseat: true, tables: [{ table_no: 2, seats: 3 }, { table_no: 1, seats: 1 }],
    });
  });

  it('tables: null asks for a fresh automatic seating', () => {
    expect(patch({ tables: null })).toMatchObject({ reseat: true, tables: null, n_people: 4 });
  });

  it('a transfer checks the target slot', () => {
    const slots = slotsWith();
    expect(patch({ tsID: 8 }, original, slots)).toMatchObject({ tsID: 8, reseat: true });
    expect(slots.find).toHaveBeenCalledWith(8);
  });

  it('naming the current slot is not a transfer', () => {
    const slots = slotsWith();
    expect(patch({ tsID: 3 }, original, slots)).toMatchObject({ tsID: 3, reseat: false });
    expect(slots.find).not.toHaveBeenCalled();
  });

  it('checks the kept requirements against a smaller party', () => {
    const booking = { ...original, requirements: [{ rID: 1, n_people: 3, description: 'Vegan', allergy: false }] };
    expect(() => patch({ n_people: 2 }, booking)).toThrow('Requirement exceeds party size');
    expect(patch({ n_people: 3 }, booking)).toMatchObject({ n_people: 3, requirements: undefined });
  });

  it.each([
    ['an empty list of tables', { tables: [] }, 'Choose tables or use null for automatic seating'],
    ['the same table twice', { tables: [{ table_no: 1, seats: 2 }, { table_no: 1, seats: 2 }] }, 'Duplicate table'],
  ])('rejects %s', (_, body, message) => {
    expect(() => patch(body)).toThrow(ValidationError);
    if (message) expect(() => patch(body)).toThrow(message);
  });
});

function fakeBookings(booking = original) {
  const saved = { ...booking, n_people: 5 };
  return {
    saved,
    atomic: vi.fn(action => action()),
    find: vi.fn().mockReturnValueOnce(booking).mockReturnValue(saved),
    duplicate: vi.fn(() => undefined),
    removeAssignments: vi.fn(),
    update: vi.fn(),
    assignTables: vi.fn(() => true),
    replaceRequirements: vi.fn(),
  };
}

function change(body, { user = employee, booking = original, bookings = fakeBookings(booking), slots = slotsWith() } = {}) {
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(NOW);
  try {
    return { bookings, slots, result: updateStaffReservation(bookings, slots, 5, body, user) };
  } finally {
    vi.useRealTimers();
  }
}

describe('updateStaffReservation', () => {
  it('only employees and wardens can change a reservation', () => {
    for (const user of [{ uID: 7, role: 'hiker' }, null]) {
      const bookings = fakeBookings();
      expect(() => change({ n_people: 5 }, { user, bookings })).toThrow(ForbiddenError);
      expect(bookings.atomic).not.toHaveBeenCalled();
    }
    expect(() => change({ n_people: 5 }, { user: warden })).not.toThrow();
  });

  it('reseats the party automatically and records who made the change', () => {
    const { bookings, slots, result } = change({ n_people: 5 });
    expect(bookings.atomic).toHaveBeenCalledOnce();
    expect(bookings.removeAssignments).toHaveBeenCalledWith(5);
    expect(bookings.update).toHaveBeenCalledWith(5, { tsID: 3, n_people: 5 }, employee.uID);
    expect(slots.tables).toHaveBeenCalledWith(3);
    expect(bookings.assignTables).toHaveBeenCalledWith(5, allocateTables(slots.tables(3), 5), employee.uID);
    expect(bookings.replaceRequirements).not.toHaveBeenCalled();
    expect(result).toEqual({ original, saved: bookings.saved });
  });

  it('uses the tables chosen by the staff', () => {
    const tables = [{ table_no: 2, seats: 4 }];
    const { bookings, slots } = change({ tables }, { user: warden });
    expect(slots.tables).not.toHaveBeenCalled();
    expect(bookings.assignTables).toHaveBeenCalledWith(5, tables, warden.uID);
  });

  it('replaces only the requirements when the seating does not change', () => {
    const { bookings } = change({ requirements: [{ description: 'Nuts', allergy: true }] });
    expect(bookings.removeAssignments).not.toHaveBeenCalled();
    expect(bookings.update).not.toHaveBeenCalled();
    expect(bookings.replaceRequirements)
      .toHaveBeenCalledWith(5, [{ n_people: null, description: 'Nuts', allergy: true }], employee.uID);
  });

  it('a reservation cancelled by the warden cannot be changed', () => {
    const bookings = fakeBookings({ ...original, status: 'cancelled' });
    bookings.find = vi.fn(() => ({ ...original, status: 'cancelled' }));
    expect(() => change({ n_people: 5 }, { bookings })).toThrow('A cancelled booking cannot be changed');
    expect(bookings.update).not.toHaveBeenCalled();
  });

  it('a reservation without a hiker profile can always be moved', () => {
    const temporary = { ...original, uID: null };
    const bookings = fakeBookings(temporary);
    bookings.find = vi.fn(() => temporary);
    expect(() => change({ tsID: 8 }, { booking: temporary, bookings })).not.toThrow();
    expect(bookings.duplicate).not.toHaveBeenCalled();
  });

  it('fails if the reservation is no longer active when it is reseated', () => {
    const bookings = fakeBookings();
    bookings.assignTables = vi.fn(() => false);
    expect(() => change({ n_people: 5 }, { bookings })).toThrow('Booking is no longer active');
  });
});

describe('notifyStaffChange after a change', () => {
  const service = (email = 'marco@mail.it') => ({ recipient: vi.fn(() => email) });
  const mail = () => ({ send: vi.fn(async () => ({ status: 'accepted', messageId: 'm1' })) });
  const saved = { ...original, n_people: 5 };

  it('emails the hiker the new details of the reservation', async () => {
    const m = mail();
    expect(await notifyStaffChange(m, service(), { original, saved }))
      .toEqual({ status: 'accepted', messageId: 'm1' });
    expect(m.send).toHaveBeenCalledWith('marco@mail.it', bookingUpdated(saved));
  });

  it('reports that emails are disabled', async () => {
    expect(await notifyStaffChange(undefined, service(), { original, saved })).toEqual({ status: 'disabled' });
  });
});
