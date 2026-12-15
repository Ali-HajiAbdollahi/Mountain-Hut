export function hikerReturned(hike) {
  return {
    subject: `Mountain Hut: Hiker returned (hike #${hike.hID})`,
    text: [
      'The hiker confirmed safe arrival. The emergency is resolved.',
      `Hiker: ${hike.hiker_name}`,
      `Destination: ${hike.destination}`,
      `Returned: ${hike.returned_at} (Europe/Rome)`,
    ].join('\n'),
  };
}