# Reading party details
GET /api/hikes/:id returns {hike: {...}} for the owner or an employee.
Anonymous 401; non-owned/missing hike 404; malformed ID 400.
GET /api/hikes/mine returns an array with participants and party_size.
GET /api/hikes/active retains its original summary contract: staff requests
GET /api/hikes/:id to read party details; POST creation and completion responses also
include these fields. participants contains ordered {position,name,phone?} records.
The stored party_size can exceed the number of named participants. If no size
was stored, it falls back to the number of hike_participants rows, or null if
none exist. The legacy party_members field is no longer returned: migration 019
dropped the hike_party_members table (MH-260).
Static /mine and /active routes must stay before /:id.