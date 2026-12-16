export function bookingCancelled(original, saved) {
  const lines = [
    'The hut has cancelled your reservation.',
    `Reference: ${original.reference}`,
    `Meal: ${original.start_time} (Europe/Rome)`,
  ];
  if (saved.cancel_reason) lines.push(`Reason: ${saved.cancel_reason}`);
  return {
    subject: `Mountain Hut: reservation cancelled (${original.reference})`,
    text: lines.join('\n'),
  };
}
