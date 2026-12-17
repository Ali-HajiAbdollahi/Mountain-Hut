// MH-08 Cancel a booking — unit tests (booking service with a fake DAO)
import { describe, it, expect, vi } from 'vitest';

import { createBookingService } from '../../services/bookingService.js';
import { ConflictError, ForbiddenError, NotFoundError } from '../../errors.js';

const hiker = { uID: 7, name: 'Marco', role: 'hiker' };

function setup({ booking = { bID: 12, uID: 7, status: 'active' }, deleted = true } = {}) {
  const bookings = {
    atomic: vi.fn(action => action()),
    find: vi.fn(() => booking),
    cancelOwned: vi.fn(() => deleted),
  };
  const slots = { find: vi.fn(), tables: vi.fn() };
  return { bookings, slots, service: createBookingService(bookings, slots) };
}

describe('bookingService.cancel', () => {
  it('deletes the booking of the logged-in hiker, in a single transaction', () => {
    const { bookings, service } = setup();
    expect(service.cancel(12, hiker)).toBeUndefined();
    expect(bookings.atomic).toHaveBeenCalledOnce();
    expect(bookings.find).toHaveBeenCalledWith(12);
    expect(bookings.cancelOwned).toHaveBeenCalledWith(12, 7);
  });

  it('fails as not found for an unknown booking', () => {
    const { bookings, service } = setup({ booking: null });
    expect(() => service.cancel(12, hiker)).toThrow(NotFoundError);
    expect(bookings.cancelOwned).not.toHaveBeenCalled();
  });

  it('fails as not found for a booking of another hiker', () => {
    const { bookings, service } = setup({ booking: { bID: 12, uID: 8, status: 'active' } });
    expect(() => service.cancel(12, hiker)).toThrow(NotFoundError);
    expect(bookings.cancelOwned).not.toHaveBeenCalled();
  });

  it('fails as not found when nothing was deleted', () => {
    const { service } = setup({ deleted: false });
    expect(() => service.cancel(12, hiker)).toThrow(NotFoundError);
  });

  it('a booking already cancelled by the staff cannot be deleted (MH-265)', () => {
    const { bookings, service } = setup({ booking: { bID: 12, uID: 7, status: 'cancelled' } });
    expect(() => service.cancel(12, hiker)).toThrow(ConflictError);
    expect(() => service.cancel(12, hiker)).toThrow('Booking already cancelled by staff');
    expect(bookings.cancelOwned).not.toHaveBeenCalled();
  });

  it('only a hiker can cancel a booking this way', () => {
    for (const user of [{ uID: 1, role: 'employee' }, { uID: 1, role: 'warden' }, undefined]) {
      const { bookings, service } = setup();
      expect(() => service.cancel(12, user)).toThrow(ForbiddenError);
      expect(bookings.atomic).not.toHaveBeenCalled();
    }
  });

  it('does not check the slot time: hikers can cancel at any time (story clarification)', () => {
    const { slots, service } = setup();
    service.cancel(12, hiker);
    expect(slots.find).not.toHaveBeenCalled();
    expect(slots.tables).not.toHaveBeenCalled();
  });
});
