import { ConflictError, ForbiddenError, NotFoundError } from '../errors.js';
import { isStaff } from '../domain/staffRoles.js';
import { staffPatch } from '../domain/staffBookingInput.js';
import { allocateTables } from '../domain/allocateTables.js';

function saveChanges(bookings, slots, original, patch, actor) {
  const { tsID, n_people, reseat, tables, requirements } = patch;
  const id = original.bID;
  if (reseat) {
    // Release before changing the composite FK. Any failure rolls this back.
    bookings.removeAssignments(id);
    bookings.update(id, { tsID, n_people }, actor);
    const chosen = tables ?? allocateTables(slots.tables(tsID), n_people);
    if (!bookings.assignTables(id, chosen, actor)) {
      throw new ConflictError('Booking is no longer active');
    }
  }
  if (requirements !== undefined) {
    bookings.replaceRequirements(id, requirements, actor);
  }
  return bookings.find(id);
}

export function updateStaffReservation(bookings, slots, id, body, user) {
  if (!isStaff(user)) throw new ForbiddenError('Staff account required');
  return bookings.atomic(() => {
    const original = bookings.find(id);
    if (!original) throw new NotFoundError('Booking not found');
    if (original.status === 'cancelled') {
      throw new ConflictError('A cancelled booking cannot be changed');
    }
    const patch = staffPatch(body, original, slots);
    if (patch.tsID !== original.tsID && original.uID != null &&
        bookings.duplicate(original.uID, patch.tsID)) {
      throw new ConflictError('Hiker already booked this slot');
    }
    const saved = saveChanges(bookings, slots, original, patch, user.uID);
    return { original, saved };
  });
}