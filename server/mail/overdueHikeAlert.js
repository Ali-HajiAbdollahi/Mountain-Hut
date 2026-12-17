export function overdueHikeAlert(hike, thresholdHours, party) {
  const lines = [
    `Hike #${hike.hID} is still open ${thresholdHours} hours after its expected return.`,
    `Hiker: ${hike.hiker_name}`,
    `Destination: ${hike.destination}`,
    `Expected return: ${hike.expected_return} (Europe/Rome)`,
  ];
  if (hike.route) lines.push(`Route: ${hike.route}`);
  if (party.participants.length) {
    lines.push(`Party: ${party.participants.map(person => person.name).join(', ')}`);
  }
  return {
    subject: `Mountain Hut: Hike #${hike.hID} overdue (+${thresholdHours}h)`,
    text: lines.join('\n'),
  };
}
