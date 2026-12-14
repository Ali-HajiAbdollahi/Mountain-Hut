import { isDeepStrictEqual } from 'node:util';

// Staff edits replace requirement rows, so rID and row order are not meaningful.
// Match by content and count each occurrence, including duplicate requirements.
function requirementDiff(before, after) {
  const counts = new Map();
  function count(rows, delta) {
    for (const { description, n_people = null, allergy } of rows) {
      const key = JSON.stringify([description, n_people, allergy]);
      const entry = counts.get(key) ?? { row: { description, n_people, allergy }, count: 0 };
      entry.count += delta;
      counts.set(key, entry);
    }
  }
  count(before, -1);
  count(after, 1);
  const removed = [];
  const added = [];
  for (const { row, count } of counts.values()) {
    const target = count < 0 ? removed : added;
    for (let i = 0; i < Math.abs(count); i++) target.push(row);
  }
  return { removed, added };
}

function snapshot(booking) {
  return {
    date: booking.start_time.slice(0, 10),
    slot: {
      tsID: booking.tsID,
      start: booking.start_time.slice(11),
      end: booking.end_time.slice(11),
    },
    partySize: booking.n_people,
    tables: booking.tables
      .map(({ table_no, seats }) => ({ table_no, seats }))
      .sort((a, b) => a.table_no - b.table_no),
  };
}

export function buildChangeSummary(original, saved) {
  const before = snapshot(original);
  const after = snapshot(saved);
  const changes = {};
  for (const key of Object.keys(before)) {
    if (!isDeepStrictEqual(before[key], after[key])) {
      changes[key] = { before: before[key], after: after[key] };
    }
  }
  const requirements = requirementDiff(original.requirements, saved.requirements);
  if (requirements.removed.length || requirements.added.length) {
    changes.requirements = requirements;
  }
  return changes;
}
