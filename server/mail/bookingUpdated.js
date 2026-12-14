const escapeHtml=value=>String(value).replace(/[&<>"']/g,c=>({
  '&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));

export function formatTables(tables) {
  return tables.length
    ? tables.map(t=>`Table ${t.table_no} (${t.seats} ${t.seats === 1 ? 'seat' : 'seats'})`).join(', ')
    : 'Not assigned';
}

export function formatRequirement(r) {
  const people = r.n_people == null ? 'People: not specified' : `People: ${r.n_people}`;
  return `${r.allergy ? 'ALLERGY — ' : ''}${people}: ${r.description}`;
}

// Hiker updates (MH-06) show the saved details. Staff updates also explain the changes.
export function bookingUpdated(b, changes = []) {
  const requirements=b.requirements.length ? b.requirements.map(formatRequirement)
    : ['No requirements specified'];
  const lines=[
    ...(changes.length
      ? ['The hut staff updated your reservation.', ...changes, 'Your current booking details:']
      : ['Your reservation has been successfully updated. Here are your new booking details:']),
    `Reference: ${b.reference}`,
    `Date: ${b.start_time.slice(0,10)}`,
    `Time slot: ${b.start_time.slice(11,16)} - ${b.end_time.slice(11,16)} (Europe/Rome)`,
    `Party size: ${b.n_people}`,
    `Assigned tables: ${formatTables(b.tables)}`,
    'Party requirements:',...requirements,
  ];
  return {
    subject:`Mountain Hut: Your Booking has been Updated (Ref: ${b.reference})`,
    text:lines.join('\n'),
    html:`<!doctype html><html lang="en"><body>${lines.map(line=>`<p>${escapeHtml(line)}</p>`).join('')}</body></html>`,
  };
}
