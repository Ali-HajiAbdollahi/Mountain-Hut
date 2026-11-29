# Reading party details
GET /api/hikes/:id returns {hike: {...}} for the owner or an employee.
Anonymous 401; non-owned/missing hike 404; malformed ID 400.
GET /api/hikes/mine returns an array with participants and party_size.
GET /api/hikes/active retains its original summary contract: staff requests
GET /api/hikes/:id to read party details; POST creation and completion responses also
include these fields. participants contains ordered {position,name} records.
Legacy/omitted list: participants=[], party_size=null, never an invented count.
Static /mine and /active routes must stay before /:id.