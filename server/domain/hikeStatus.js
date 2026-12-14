import { slotTime } from './time.js';

// For open hikes, lateness starts immediately after the expected return.
// The two-hour delay only applies to the first MH-24 notification.
export function isPastExpectedReturn(expectedReturn, nowMs = Date.now()) {
  return slotTime(expectedReturn).toMillis() < nowMs;
}
