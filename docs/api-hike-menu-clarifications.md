# Menu and hike clarifications

Deploy database/migrations/021_hike_resolutions.sql on existing databases at 020
before starting the API. New installations use database/schema.sql.
All endpoints use the existing session cookie. Local times are in Europe/Rome.

## MH-10 · Menus

Employees and wardens use PUT /api/timeslots/:id/menu with a non-empty
menu string as before. DELETE /api/timeslots/:id/menu returns 204 even
when a future slot has no menu. A missing slot returns 404. Both operations
return 409 from the start of the slot. Replacing a week cannot delete a
started slot with a menu. Menus are scoped to a single slot.

## MH-20 · Registration

POST /api/hikes returns 409 if the current hiker already has an open hike
intersecting the new interval. Intervals include departure and exclude
expected return. Adjacent hikes are allowed. Completed and cancelled hikes
are ignored. The registration check runs inside the SQLite write transaction.

## MH-23 · Party details

PATCH /api/hikes/:id/party is restricted to the hiker who owns the hike.
Omit unchanged fields. Example request:

```json
{
  "party_size": 3,
  "participants": [
    {"name": "Anna", "surname": "Rossi", "phone": "3330000000"},
    {"name": "Luca Verdi"}
  ]
}
```

The participants array replaces the whole list. Send [] to remove all
names while preserving the size. Send party_size as well when increasing
the list beyond the current size. An unknown size is inferred from a
non-empty list. Use a size from 1 to 100. Phone is optional. As on creation,
the returned name is a single full name. Do not send position or duplicate
the surname when editing a returned name.

Success: 200 with {hike}. Invalid input: 400. Missing or foreign hike: 404.
A closed hike or a hike whose departure time has arrived: 409.
No session: 401. Wrong role: 403.

## MH-24 · Safe return after an alert

POST /api/hikes/:id/complete is unchanged. After the first confirmation
for a hike with an existing overdue alert, a single durable notice is created.
A confirmation before departure or before an alert creates no notice.
The existing overdue list and its cursor are unchanged.

Poll GET /api/hikes/resolutions?after=0 separately as an employee or warden.
Example response:

```json
{
  "resolutions": [
    {
      "resolution_id": 9,
      "type": "hiker_returned",
      "hID": 42,
      "hiker_name": "Anna Rossi",
      "destination": "Lago",
      "returned_at": "2026-12-14 16:20"
    }
  ],
  "nextCursor": 9,
  "hasMore": false
}
```

Show a resolved-emergency pop-up, remove stale overdue items for the same
hID and acknowledge dismissal via POST /api/hikes/resolutions/9/ack
with an empty object. Acknowledgement is per staff account and idempotent
(204, or 404 for an unknown notice). Use the resolution ID, not the hike ID.
Follow nextCursor while hasMore is true. Start from zero on login to recover
unacknowledged items. Deduplicate by resolution_id while the dialog is open.

The scheduler sends a return message only after at least one overdue
email for that hike was accepted by SMTP. Requires MAIL_MODE=smtp,
OVERDUE_EMAIL_ENABLED=true and OVERDUE_WARDEN_EMAIL. A pending overdue
email is cancelled on return. A message already in flight cannot be recalled.
The return email reuses the configured retry policy. Staff notices do not
depend on SMTP. This change does not implement the client dialog.