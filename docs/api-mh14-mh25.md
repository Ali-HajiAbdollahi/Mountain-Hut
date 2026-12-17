# Mountain Hut Backend API · MH-14 and MH-25

Use the Flutter base URL `http://localhost:3001/api`. The paths below include `/api`.
For example, append `/hikes/active` to that base URL. Sign in through `POST /api/sessions`
and send the `mh.sid` session cookie. The server reads the role from the session.

Meal and hike times use `YYYY-MM-DD HH:mm` in `Europe/Rome`. Booking audit timestamps
(`created_at`, `updated_at`, `cancelled_at`) use `YYYY-MM-DD HH:mm:ss` in UTC.

## MH-14 · Reservation notifications

| Method and path | Access | Example JSON body |
| --- | --- | --- |
| `PATCH /api/staff/bookings/:id` | Employee or warden | `{"tsID":23,"n_people":4}` |
| `POST /api/staff/bookings/:id/cancel` | Warden | `{"reason":"Kitchen closed"}` or `{}` |

Both operations return `200 OK` with `{ "booking": ... , "notification": ... }`.
The booking contains the saved values. See [staff reservations](api-staff-bookings.md)
for request fields and validation rules.

The server attempts delivery to the **booking holder** after committing the change.
A transfer email includes the previous and new meal times. The email also describes
changes to seating, party size and dietary requirements, including removals.
Cancellation emails identify the booking and include the reason when supplied.
Rejected requests and repeated cancellations do not send email.

| `notification.status` | Meaning |
| --- | --- |
| `accepted` | The SMTP server accepted the message. An optional `messageId` identifies it. Inbox delivery is unconfirmed. |
| `failed` | Notification processing or delivery failed. The reservation change still stands. |
| `disabled` | Mail delivery is disabled. |
| `skipped` | No recipient address was available, or no booking values changed. |

When a temporary hiker has no email address, the response contains this `notification` field
alongside the saved booking (excerpt).

```json
{
  "notification": { "status": "skipped" }
}
```

When the submitted values match the saved details, the response contains this field instead.

```json
{
  "notification": { "status": "skipped", "reason": "no_changes" }
}
```

Show the saved booking even when email fails. Retrying the mutation can cause duplicate changes.

### My Bookings

- `GET /api/bookings` returns an array ordered by current meal start time and booking ID, or `[]`.
- `GET /api/bookings/:id` returns one booking object. An unknown ID or another hiker's booking returns `404`.

Both operations require a hiker session and only expose that hiker's reservations.
Use `tsID`, `start_time` and `end_time` for the current meal. A staff cancellation
leaves the booking visible with `status: "cancelled"` and releases its tables.
An active booking has `status: "active"`. Older rows migrated by `018_booking_status.sql`
start as active with null update and cancellation fields.

Example detail response after a transfer followed by a cancellation

```json
{
  "bID": 42,
  "reference": "MH-42",
  "uID": 7,
  "tsID": 23,
  "contact_name": "Alex Example",
  "contact_phone": null,
  "n_people": 4,
  "start_time": "2027-01-08 19:00",
  "end_time": "2027-01-08 20:00",
  "status": "cancelled",
  "created_at": "2027-01-02 09:00:00",
  "created_by": null,
  "updated_at": "2027-01-03 14:30:00",
  "updated_by": 3,
  "cancelled_at": "2027-01-04 10:15:00",
  "cancelled_by": 9,
  "cancel_reason": "Kitchen closed",
  "tables": [],
  "requirements": []
}
```

`cancel_reason` can be `null` even for a cancelled booking. Use `status` to decide
whether to show a cancellation.

## MH-25 · Overdue hikes

### GET /api/hikes/active

Employees and wardens receive an array of started hikes with no recorded return,
ordered by `expected_return` and `hID`. An empty list is `[]`. The existing
[MH-21 summary](api-mh11-mh20-mh21.md) gains a boolean `overdue`.

At exactly the expected return instant, `overdue` is `false`. It becomes `true`
as soon as that instant has passed. The first MH-24 alert waits two hours.
Recording a return removes the hike from the list.

Example at 16:30 hut time on 8 January 2027

```json
[
  {
    "hID": 17,
    "hiker_name": "Alex Example",
    "destination": "Chiaretto Lake",
    "route": "East ridge",
    "expected_return": "2027-01-08 16:00",
    "waypoints": [{ "position": 1, "name": "Old Bridge" }],
    "overdue": true
  }
]
```

### GET /api/hikes/:id/emergency

**Warden only.** Use the positive integer `hID` from the active list.
The server rechecks the hike on every request. Show the action only to a warden
when `overdue` is true. On `409`, close the details and refresh the active list.

`GET /api/hikes/17/emergency` returns `200 OK` with a single JSON object and
`Cache-Control: no-store`. The example shows a party of four with two named participants.

```json
{
  "hID": 17,
  "destination": "Chiaretto Lake",
  "route": "East ridge",
  "departure_time": "2027-01-08 08:00",
  "expected_return": "2027-01-08 16:00",
  "overdue": true,
  "hiker": {
    "uID": 7,
    "name": "Alex Example",
    "email": "alex@example.org",
    "phone": null,
    "notes": "Registered mountain guide"
  },
  "emergency_contact": { "name": "Jo Example", "phone": "+39 000 000 0001" },
  "waypoints": [{ "position": 1, "name": "Old Bridge" }],
  "party_size": 4,
  "participants": [
    { "position": 1, "name": "Sam Example", "phone": "+39 000 000 0000" },
    { "position": 2, "name": "Kim Example" }
  ]
}
```

- `hiker` contains the registered hiker's ID, name, email, phone and notes given at registration. The phone and the notes can be `null`.
- `emergency_contact` is the optional emergency contact of that hiker, `{name, phone}`, or `null` when none was given.
- `party_size` can be `null` or exceed the number of named participants.
  A participant without a phone omits the `phone` field. Both ordered arrays can be empty.

| HTTP status | Error code | Meaning |
| --- | --- | --- |
| 400 | `VALIDATION_ERROR` | Invalid hike ID, such as `0` or `abc`. |
| 401 | `UNAUTHENTICATED` | No valid session. |
| 403 | `FORBIDDEN` | The signed-in user lacks the required role. |
| 403 | `PASSWORD_CHANGE_REQUIRED` | A password change is required before proceeding. |
| 404 | `NOT_FOUND` | Unknown hike. |
| 409 | `CONFLICT` | The hike is not overdue, has been completed or was cancelled. |

Example when the hiker has already returned

```json
{
  "error": {
    "code": "CONFLICT",
    "message": "Emergency details are only available for overdue hikes"
  }
}
```
