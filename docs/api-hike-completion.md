# Safe arrival API
GET /api/hikes/mine: hiker session, array of own uncompleted hikes (including future hikes).
POST /api/hikes/:id/complete with {}: hiker session, returns 200 {hike: {...}}.
The first confirmation records server time in Europe/Rome in returned_at.
Repeating confirmation returns the stored timestamp unchanged.
400 malformed ID/body; 401 anonymous; 403 wrong role; 404 absent or other owner's
hike; 409 departure still in future. Completed hikes disappear from /mine and /active.
No user ID or completion timestamp is accepted from the request.