import { ConflictError, NotFoundError, ValidationError } from '../errors.js';
import { onlyKeys, positiveInt } from './validation.js';
import { slotTime } from './time.js';

export function requireSlotNotStarted(startTime, now = Date.now()) {
  if (slotTime(startTime).toMillis() <= now) {
    throw new ConflictError('The slot has already started');
  }
}

export function requirementsInput(rows, partySize) {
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

function tableInput(rows, partySize) {
  if (!Array.isArray(rows) || !rows.length) {
    throw new ValidationError('Choose tables or use null for automatic seating');
  }
  const seen = new Set();
  let total = 0;
  const result = rows.map(row => {
    onlyKeys(row, ['table_no', 'seats']);
    const table_no = positiveInt(row.table_no, 'table_no');
    const seats = positiveInt(row.seats, 'seats');
    if (seen.has(table_no)) throw new ValidationError('Duplicate table');
    seen.add(table_no);
    total += seats;
    return { table_no, seats };
  });
  if (total !== partySize) throw new ValidationError('Seats must match party size');
  return result;
}

export function staffPatch(body, original, slots, now = Date.now()) {
  onlyKeys(body, ['tsID', 'n_people', 'requirements', 'tables']);
  if (!Object.keys(body).length) throw new ValidationError('Empty update');
  const has = key => Object.hasOwn(body, key);
  requireSlotNotStarted(original.start_time, now);
  const tsID = has('tsID') ? positiveInt(body.tsID, 'tsID') : original.tsID;
  const n = has('n_people') ? positiveInt(body.n_people, 'n_people') : original.n_people;
  if (tsID !== original.tsID) {
    const target = slots.find(tsID);
    if (!target) throw new NotFoundError('Slot not found');
    requireSlotNotStarted(target.start_time, now);
  }

  // Stored rows also contain rID. Only validate writable fields.
  const rows = has('requirements') ? body.requirements :
    original.requirements.map(({ n_people, description, allergy }) =>
      ({ n_people, description, allergy }));
  const validated = requirementsInput(rows, n);
  const tables = has('tables') && body.tables !== null ? tableInput(body.tables, n) : null;
  return {
    tsID, n_people: n, tables,
    reseat: has('tables') || tsID !== original.tsID || n !== original.n_people,
    requirements: has('requirements') ? validated : undefined,
  };
}