import { ValidationError } from '../errors.js';
import { onlyKeys } from './validation.js';

export function partyInput(value) {
  // Omitted list keeps compatibility with the existing Flutter form.
  if (value === undefined) return undefined;
  if (!Array.isArray(value) || value.length === 0 || value.length > 100) {
    throw new ValidationError('participants must contain 1 to 100 people');
  }
  return value.map(person => {
    onlyKeys(person, ['name', 'phone']);
    if (typeof person.name !== 'string' || !person.name.trim() || person.name.trim().length > 200) {
      throw new ValidationError('Participant name must contain 1 to 200 characters');
    }
    if (person.phone != null &&
        (typeof person.phone !== 'string' || person.phone.trim().length > 50)) {
      throw new ValidationError('Participant phone must be at most 50 characters');
    }
    const phone = person.phone?.trim();
    return { name: person.name.trim(), ...(phone ? { phone } : {}) };
  });
}