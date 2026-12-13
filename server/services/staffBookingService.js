import { isStaff } from '../domain/staffRoles.js';
import { randomBytes } from 'node:crypto';
import {
  ConflictError,
  ForbiddenError,
  NotFoundError,
  ValidationError,
} from '../errors.js';
import { onlyKeys, positiveInt } from '../domain/validation.js';
import { dateOnly, slotTime } from '../domain/time.js';
import { allocateTables } from '../domain/allocateTables.js';

function requireSlotNotStarted(startTime, now = Date.now()) {
  if (slotTime(startTime).toMillis() <= now) {
    throw new ConflictError('The slot has already started');
  }
}

function requirementsInput(rows, partySize) {
  if (!Array.isArray(rows)) {
    throw new ValidationError('requirements must be an array');
  }

  return rows.map(row => {
    onlyKeys(row, ['n_people', 'description', 'allergy']);

    if (typeof row.description !== 'string' || !row.description.trim()) {
      throw new ValidationError('Requirement description is required');
    }

    if (typeof row.allergy !== 'boolean') {
      throw new ValidationError('allergy must be boolean');
    }

    if (
      row.n_people != null &&
      positiveInt(row.n_people, 'requirement n_people') > partySize
    ) {
      throw new ValidationError('Requirement exceeds party size');
    }

    return {
      n_people: row.n_people ?? null,
      description: row.description.trim(),
      allergy: row.allergy,
    };
  });
}

function hikerInput(value) {
  onlyKeys(value, ['mode', 'uID', 'name', 'email', 'phone']);

  if (value.mode === 'existing') {
    onlyKeys(value, ['mode', 'uID']);
    return {
      mode: 'existing',
      uID: positiveInt(value.uID, 'hiker uID'),
    };
  }

  if (value.mode === 'temporary') {
    onlyKeys(value, ['mode', 'name', 'phone']);

    if (typeof value.name !== 'string' || !value.name.trim()) {
      throw new ValidationError('Hiker name is required');
    }

    if (value.phone != null && typeof value.phone !== 'string') {
      throw new ValidationError('phone must be a string');
    }

    return {
      mode: 'temporary',
      name: value.name.trim(),
      phone: value.phone?.trim() || null,
    };
  }

  if (value.mode === 'register') {
    onlyKeys(value, ['mode', 'name', 'email', 'phone']);

    for (const field of ['name', 'email', 'phone']) {
      if (typeof value[field] !== 'string' || !value[field].trim()) {
        throw new ValidationError(`${field} is required`);
      }
    }

    return {
      mode: 'register',
      profile: {
        name: value.name,
        email: value.email,
        phone: value.phone,
      },
    };
  }

  throw new ValidationError('hiker mode must be existing, temporary, or register');
}

export function createStaffBookingService(users, bookings, slots, auth) {
  return {
    cancelAsWarden(id, body, user) {
      if (user?.role !== 'warden') throw new ForbiddenError('Warden required');
      onlyKeys(body, ['reason']);
      if (body.reason != null &&
          (typeof body.reason !== 'string' || !body.reason.trim())) {
        throw new ValidationError('Invalid cancellation reason');
      }
      const reason = body.reason?.trim() ?? null;
      return bookings.atomic(() => {
        const original = bookings.find(id);
        if (!original) throw new NotFoundError('Booking not found');
        if (!bookings.cancel(id, user.uID, reason)) {
          throw new ConflictError('Booking already cancelled');
        }
        return { original, saved: bookings.find(id) };
      });
    },

    recipient(booking) {
      if (booking.uID == null) return null;
      return users.findById(booking.uID)?.email ?? null;
    },

    listForStaff(query, user) {
      if (!isStaff(user)) throw new ForbiddenError('Staff account required');
      onlyKeys(query, ['date', 'status']);
      const { date, status } = query;
      if (date !== undefined) dateOnly(date);
      if (status !== undefined && !['active', 'cancelled'].includes(status)) {
        throw new ValidationError('Invalid booking status');
      }
      return bookings.listForStaff({ date, status });
    },

    searchHikers(query, employee) {
      if (!isStaff(employee)) {
        throw new ForbiddenError('Employee account required');
      }

      if (typeof query !== 'string' || query.trim().length < 2) {
        throw new ValidationError('Search query must contain at least 2 characters');
      }

      return users.searchHikers(query);
    },

    create(body, employee) {
      if (!isStaff(employee)) {
        throw new ForbiddenError('Employee account required');
      }

      onlyKeys(body, ['hiker', 'tsID', 'n_people', 'requirements']);

      const hiker = hikerInput(body.hiker);
      const tsID = positiveInt(body.tsID, 'tsID');
      const partySize = positiveInt(body.n_people, 'n_people');
      const requirements = requirementsInput(body.requirements ?? [], partySize);
      let generatedPassword = null;

      const booking = bookings.atomic(() => {
        const slot = slots.find(tsID);
        if (!slot) {
          throw new NotFoundError('Slot not found');
        }

        requireSlotNotStarted(slot.start_time);

        let profile;

        if (hiker.mode === 'existing') {
          profile = users.findById(hiker.uID);

          if (!profile || profile.role !== 'hiker') {
            throw new NotFoundError('Hiker not found');
          }

          if (bookings.duplicate(profile.uID, tsID)) {
            throw new ConflictError('This hiker already has a booking in this slot');
          }
        } else if (hiker.mode === 'register') {
          generatedPassword = randomBytes(18).toString('base64url');
          profile = auth.register({
            ...hiker.profile,
            password: generatedPassword,
            mustChangePassword: true,
          });
        } else {
          profile = {
            uID: null,
            name: hiker.name,
            phone: hiker.phone,
          };
        }

        const assignments = allocateTables(slots.tables(tsID), partySize);
        const bID = bookings.insert({
          tsID,
          uID: profile.uID,
          contact_name: profile.name,
          contact_phone: profile.phone ?? null,
          n_people: partySize,
          created_by: employee.uID,
        });

        bookings.assign(bID, tsID, assignments);
        bookings.addRequirements(bID, requirements);

        return bookings.find(bID);
      });

      return { booking, generatedPassword };
    },
  };
}