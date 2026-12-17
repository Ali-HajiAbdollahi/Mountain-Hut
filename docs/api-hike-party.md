# Hike participants contract
POST /api/hikes retains destination, route, departure_time, expected_return, waypoints.
Optional fields: `"party_size": 5` and
`"participants": [{"name":"Marco Bianchi","phone":"3331112222"},{"name":"Sara Verdi"}]`.
Party size is the total number of hikers, including the registering hiker.
The list may contain only the people whose details are known; include the registering
hiker if their details are listed.
The server does not silently add a participant or match people to user accounts.
Party size is an integer from 1 to 100 and may be omitted, including when no
participants are supplied. A provided list contains 1 to 100 entries and cannot
exceed the provided party size. If size is omitted, it is derived from the list;
if both are omitted, it is unknown (`null`). Names are required, trimmed and
1–200 characters. Phone is optional or null, trimmed, and at most 50 characters;
blank phone is omitted from responses. Empty explicit lists, invalid values and
extra participant fields return 400 `VALIDATION_ERROR`.
Creation remains one transaction for hike, waypoints and participants.
201 response remains {hike: {...}}. No separate participant write endpoint.

Existing databases need migration 017 after the earlier migrations. Back up the
database, stop the server, and run from the repository root:
`node database/migrations/017_hike_party_size_and_phone.js database/mountain_hut.db`.
It may be rerun safely; do not rerun migration 016 afterwards because it rebuilds
the hikes table using the older schema. Fresh databases use `schema.sql`.