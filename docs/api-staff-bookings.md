# Staff reservations · Sprint 4

Use the session cookie from POST /api/sessions. Send JSON for mutations.
The server reads the actor from the session. Do not send uID or role.

## GET /api/staff/bookings

Employees and wardens. Optional filters: date (YYYY-MM-DD, Europe/Rome)
and status (active or cancelled). Example: GET /api/staff/bookings?date=2027-01-08&status=active
returns 200 with a JSON array in listForStaff order. Each item is a DAO
booking with status, tables, requirements and its meal times. No matches: [].

## POST /api/staff/bookings/:id/cancel

Wardens only. No body, {}, or {"reason":"Kitchen closed"}.
The optional reason may be null or a non-blank string. The booking stays
in history. Its tables are released. Success: 200 with booking and notification.

## PATCH /api/staff/bookings/:id

Employees and wardens. Both the original and the destination meal must
start in the future (Europe/Rome). Use positive numeric IDs.
Omit unchanged fields. Do not include generated fields such as rID.

### Same slot

PATCH /api/staff/bookings/42

```json
{
  "n_people": 4,
  "requirements": [
    {"description":"Peanuts","allergy":true,"n_people":1}
  ],
  "tables": [{"table_no":1,"seats":3},{"table_no":2,"seats":1}]
}
```

### Transfer with automatic seating

PATCH /api/staff/bookings/42

```json
{"tsID": 23}
```

Use IDs for actual future slots. A transfer or a size change automatically
reassigns seats unless explicit tables are provided. Otherwise omitted tables
are preserved. Use tables: null to request a fresh automatic allocation.
An empty table array is invalid. With explicit tables, use distinct numbers
in the target slot and positive seat counts totalling the new party size.

Requirements replace the whole list. Send requirements: [] to clear it.
Each row has a non-blank description, boolean allergy and optional positive
n_people no greater than the party size (null means unspecified).
Counts may overlap. Retained requirements must still fit a smaller party.

Success: 200 with {booking, notification}. The saved booking includes
updated_by and updated_at for changes. The notification status is accepted,
failed, disabled or skipped (no recipient). Delivery happens after commit.
Do not repeat a successful mutation because delivery failed.

## Errors

- 400: malformed ID, query or payload, invalid table or totals.
- 401: missing session. 403: insufficient permission or pending password change.
- 404: unknown reservation or target slot.
- 409: already cancelled, started slot on PATCH, duplicate booking or insufficient capacity.
  A failed transfer preserves the original slot, seats and requirements.

Hikers keep DELETE /api/bookings/:id for their own active reservations (204).
A staff-cancelled reservation cannot be edited or deleted by the hiker.