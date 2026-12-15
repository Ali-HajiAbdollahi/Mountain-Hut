import { bookingUpdated, formatRequirement, formatTables } from './bookingUpdated.js';

function meal(booking) {
  return `${booking.start_time} - ${booking.end_time.slice(11)} (Europe/Rome)`;
}

export function staffBookingUpdated(original, saved, changes) {
  const lines = [];
  if (changes.date || changes.slot) {
    lines.push(`Previous meal: ${meal(original)}`, `New meal: ${meal(saved)}`);
  }
  // The assigned seats total the party size. Show both seating plans together.
  if (changes.tables) {
    if (changes.partySize) {
      lines.push(`Party size changed from ${changes.partySize.before} to ${changes.partySize.after}.`);
    }
    lines.push(`Previous tables: ${formatTables(changes.tables.before)}`);
    lines.push(`New tables: ${formatTables(changes.tables.after)}`);
  }
  if (changes.requirements) {
    for (const row of changes.requirements.removed) {
      lines.push(`Removed requirement: ${formatRequirement(row)}`);
    }
    for (const row of changes.requirements.added) {
      lines.push(`Added requirement: ${formatRequirement(row)}`);
    }
  }
  return bookingUpdated(saved, lines);
}
