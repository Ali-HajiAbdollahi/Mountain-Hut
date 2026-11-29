# Hike participants contract
POST /api/hikes retains destination, route, departure_time, expected_return, waypoints.
Optional new field: "participants": [{"name":"Marco Bianchi"},{"name":"Sara Verdi"}].
List includes the registering hiker once, supplied explicitly by the client.
The server does not silently add a participant or match people to user accounts.
Names are trimmed; 1..100 entries; 1..200 characters per name. These are proposed
technical limits. Empty explicit lists, extra participant fields and non-string names
return 400. No client party_size accepted: size is derived from the list.
Omitting participants remains supported for the old frontend. Such hikes return
participants=[] and party_size=null once MH-200 is integrated (unknown, not zero).
Creation remains one transaction for hike, waypoints and participants.
201 response remains {hike: {...}}. No separate participant write endpoint.