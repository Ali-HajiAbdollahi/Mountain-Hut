# Safe arrival API
GET /api/hikes/mine: hiker session, array of own uncompleted hikes (including future hikes).
Each hike carries a boolean `overdue`: true once expected_return (hut time) has passed, false
otherwise (on time or not started yet). Only /mine adds this field.
POST /api/hikes/:id/complete with {}: hiker session, returns 200 {hike: {...}}.
The first confirmation records server time in Europe/Rome in returned_at.
Repeating confirmation returns the stored timestamp unchanged.

## Completing a hike before it starts (cancellation)
A hike can be completed at any time. If departure_time is still in the future, completing it
cancels the hike: the call also returns 200 {hike: {...}}, with returned_at earlier than
departure_time. There is no separate cancel endpoint and no 409 for a hike that has not started.
Completed and cancelled hikes disappear from /mine and /active, and a cancelled hike never
becomes active.

Errors: 400 malformed ID/body; 401 anonymous; 403 wrong role; 404 absent or other owner's
hike.
No user ID or completion timestamp is accepted from the request.

## Database
The hikes table has no CHECK on returned_at. Migration 016_hike_cancellation.sql rebuilds the
table of an existing database without losing data; it switches foreign keys off during the
rebuild itself.