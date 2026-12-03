import { partyInput } from './partyInput.js';
import { ValidationError } from '../errors.js';
import { slotTime } from './time.js';
import { onlyKeys } from './validation.js';

function requiredText(value, field) {
  if (typeof value !== 'string' || !value.trim()) {
    throw new ValidationError(`${field} is required`);
  }

  return value.trim();
}

export function hikeInput(body, now = Date.now()) {
  onlyKeys(body, [
    'destination',
    'route',
    'departure_time',
    'expected_return',
    'waypoints',
    'participants',
    'party_size',
  ]);

  const destination = requiredText(body.destination, 'destination');
  const route = requiredText(body.route, 'route');
  const departure = slotTime(body.departure_time);
  const expectedReturn = slotTime(body.expected_return);

  if (departure.toMillis() < now) {
    throw new ValidationError('departure_time cannot be in the past');
  }

  if (expectedReturn.toMillis() <= departure.toMillis()) {
    throw new ValidationError('expected_return must be after departure_time');
  }

  const waypoints = body.waypoints === undefined ? [] : body.waypoints;
  if (!Array.isArray(waypoints)) {
    throw new ValidationError('waypoints must be an array');
  }

  const validatedWaypoints = waypoints.map(point => {
    onlyKeys(point, ['name']);
    return { name: requiredText(point.name, 'waypoint name') };
  });

  const participants = partyInput(body.participants);
  if (body.party_size !== undefined &&
      (!Number.isInteger(body.party_size) || body.party_size < 1 || body.party_size > 100)) {
    throw new ValidationError('party_size must be an integer between 1 and 100');
  }
  if (body.party_size !== undefined && participants && body.party_size < participants.length) {
    throw new ValidationError('party_size cannot be smaller than the number of participants');
  }

  return {
    participants,
    party_size: body.party_size ?? participants?.length,
    destination,
    route,
    departure_time: body.departure_time,
    expected_return: body.expected_return,
    waypoints: validatedWaypoints,
  };
}