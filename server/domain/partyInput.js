import { ValidationError } from '../errors.js';
import { onlyKeys } from './validation.js';

export function partySizeInput(size, people) {
  if (size !== undefined && (!Number.isInteger(size) || size < 1 || size > 100)) {
    throw new ValidationError('party_size must be an integer between 1 and 100');
  }
  if (size !== undefined && people && size < people.length) {
    throw new ValidationError('party_size cannot be smaller than the number of participants');
  }
  return size ?? (people?.length || null);
}

export function partyPatch(body, hike) {
  onlyKeys(body, ['participants', 'party_size']);
  if (!Object.keys(body).length) throw new ValidationError('Provide party details');
  const people = body.participants;
  const participants = Array.isArray(people) && !people.length ? [] : partyInput(people);
  const size = Object.hasOwn(body, 'party_size') ? body.party_size : hike.party_size ?? undefined;
  return { participants, party_size: partySizeInput(size, participants ?? hike.participants) };
}

export function partyInput(value) {
  // Omitted list keeps compatibility with the existing Flutter form.
  if (value === undefined) return undefined;
  if (!Array.isArray(value) || value.length === 0 || value.length > 100) {
    throw new ValidationError('participants must contain 1 to 100 people');
  }
  return value.map(person => {
    onlyKeys(person, ['name', 'surname', 'phone']);
    if (person.surname !== undefined &&
        (typeof person.surname !== 'string' || !person.surname.trim())) {
      throw new ValidationError('Participant surname must be a non-empty string');
    }
    if (typeof person.name !== 'string' || !person.name.trim() || person.name.trim().length > 200) {
      throw new ValidationError('Participant name must contain 1 to 200 characters');
    }
    if (person.phone != null &&
        (typeof person.phone !== 'string' || person.phone.trim().length > 50)) {
      throw new ValidationError('Participant phone must be at most 50 characters');
    }
    const phone = person.phone?.trim();
    // Preserve the full-name format consumed by existing clients and alert emails.
    const name = [person.name.trim(), person.surname?.trim()].filter(Boolean).join(' ');
    if (name.length > 200) throw new ValidationError('Full name exceeds 200 characters');
    return { name, ...(phone ? { phone } : {}) };
  });
}