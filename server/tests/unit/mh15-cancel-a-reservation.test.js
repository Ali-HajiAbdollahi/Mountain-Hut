// MH-15 Cancel a reservation — unit tests (warden role, staff booking service, cancellation email)
import { describe, it, expect, vi } from 'vitest';

import { createStaffBookingService } from '../../services/staffBookingService.js';
import { notifyStaffChange } from '../../services/staffNotificationService.js';
import { isStaff } from '../../domain/staffRoles.js';
import { ConflictError, ForbiddenError } from '../../errors.js';

const warden = { uID: 9, role: 'warden' };
const employee = { uID: 1, role: 'employee' };
const hiker = { uID: 7, role: 'hiker' };

const active = { bID: 5, uID: 7, reference: 'MH-5', status: 'active', start_time: '2026-12-05 12:00' };
const cancelled = { ...active, status: 'cancelled', cancel_reason: 'Kitchen closed' };

function setup({ booking = active, cancels = true } = {}) {
  const users = {
    findById: vi.fn(uID => (uID === 7 ? { uID: 7, email: 'marco@mail.it' } : undefined)),
    searchHikers: vi.fn(() => [{ uID: 7 }]),
  };
  const bookings = {
    atomic: vi.fn(action => action()),
    find: vi.fn()
      .mockReturnValueOnce(booking)
      .mockReturnValue(booking && { ...booking, status: 'cancelled' }),
    cancel: vi.fn(() => cancels),
    listForStaff: vi.fn(() => [active]),
  };
  return { users, bookings, service: createStaffBookingService(users, bookings, {}, {}) };
}

describe('MH-262 the warden is a member of the staff', () => {
  it('employees and wardens are staff, hikers are not', () => {
    expect(isStaff(employee)).toBe(true);
    expect(isStaff(warden)).toBe(true);
    expect(isStaff(hiker)).toBe(false);
    expect(isStaff(undefined)).toBe(false);
  });

  it('the warden can search hikers like an employee', () => {
    const { users, service } = setup();
    expect(service.searchHikers('marco', warden)).toEqual([{ uID: 7 }]);
    expect(users.searchHikers).toHaveBeenCalledWith('marco');
    expect(() => service.searchHikers('marco', hiker)).toThrow(ForbiddenError);
  });
});

describe('MH-264 cancelAsWarden', () => {
  it('cancels the reservation with the trimmed reason and returns it before and after', () => {
    const { bookings, service } = setup();
    const result = service.cancelAsWarden(5, { reason: '  Kitchen closed ' }, warden);
    expect(bookings.atomic).toHaveBeenCalledOnce();
    expect(bookings.cancel).toHaveBeenCalledWith(5, warden.uID, 'Kitchen closed');
    expect(result).toEqual({ original: active, saved: { ...active, status: 'cancelled' } });
  });

  it.each([[{}], [{ reason: null }]])('the reason is optional (%j)', body => {
    const { bookings, service } = setup();
    service.cancelAsWarden(5, body, warden);
    expect(bookings.cancel).toHaveBeenCalledWith(5, warden.uID, null);
  });

  it('only the warden can cancel', () => {
    for (const user of [employee, hiker, null]) {
      const { bookings, service } = setup();
      expect(() => service.cancelAsWarden(5, {}, user)).toThrow(ForbiddenError);
      expect(bookings.atomic).not.toHaveBeenCalled();
    }
  });

  it('a reservation already cancelled cannot be cancelled again', () => {
    const { service } = setup({ cancels: false });
    expect(() => service.cancelAsWarden(5, {}, warden)).toThrow(ConflictError);
    expect(() => setup({ cancels: false }).service.cancelAsWarden(5, {}, warden))
      .toThrow('Booking already cancelled');
  });
});

describe('MH-263 listForStaff', () => {
  it('employees and wardens see the reservations, with the filters given', () => {
    const { bookings, service } = setup();
    expect(service.listForStaff({}, employee)).toEqual([active]);
    expect(bookings.listForStaff).toHaveBeenLastCalledWith({ date: undefined, status: undefined });
    service.listForStaff({ date: '2026-12-05', status: 'cancelled' }, warden);
    expect(bookings.listForStaff).toHaveBeenLastCalledWith({ date: '2026-12-05', status: 'cancelled' });
  });

  it('a hiker cannot see the reservations of the hut', () => {
    const { bookings, service } = setup();
    expect(() => service.listForStaff({}, hiker)).toThrow(ForbiddenError);
    expect(bookings.listForStaff).not.toHaveBeenCalled();
  });
});

describe('recipient of the notification', () => {
  it('is the email of the hiker who owns the reservation', () => {
    expect(setup().service.recipient(active)).toBe('marco@mail.it');
  });

  it('is missing for a reservation without a profile or with an unknown profile', () => {
    const { users, service } = setup();
    expect(service.recipient({ ...active, uID: null })).toBeNull();
    expect(users.findById).not.toHaveBeenCalled();
    expect(service.recipient({ ...active, uID: 8 })).toBeNull();
  });
});

describe('notifyStaffChange after a cancellation', () => {
  const service = { recipient: vi.fn(() => 'marco@mail.it') };
  const mail = () => ({ send: vi.fn(async () => ({ status: 'accepted' })) });

  it('tells the hiker the reservation, the meal and the reason', async () => {
    const m = mail();
    expect(await notifyStaffChange(m, service, { original: active, saved: cancelled }))
      .toEqual({ status: 'accepted' });
    expect(m.send).toHaveBeenCalledWith('marco@mail.it', {
      subject: 'Mountain Hut: reservation cancelled (MH-5)',
      text: [
        'The hut has cancelled your reservation.',
        'Reference: MH-5',
        'Meal: 2026-12-05 12:00 (Europe/Rome)',
        'Reason: Kitchen closed',
      ].join('\n'),
    });
  });

  it('leaves out the reason when there is none', async () => {
    const m = mail();
    await notifyStaffChange(m, service, { original: active, saved: { ...cancelled, cancel_reason: null } });
    expect(m.send.mock.calls[0][1].text).not.toContain('Reason');
  });
});
