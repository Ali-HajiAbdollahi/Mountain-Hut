# MH-24 employee overdue alert API

Both endpoints require an employee session. The server uses the authenticated account's ID.

## GET /api/hikes/alerts

Omit `after` or use `after=0` to read the first page of unacknowledged alerts. For incremental polling, send `after` with the previous `nextCursor`. The cursor is a nonnegative safe integer. Alerts are ordered by ascending `alert_id`, with up to 50 results per response. Fetch the next page immediately when `hasMore` is true.

Example response with status `200`

```json
{
  "alerts": [
    {
      "alert_id": 42,
      "hID": 7,
      "threshold_hours": 2,
      "created_at": "2026-12-01T15:00:00.000Z",
      "hiker_name": "Marco Rossi",
      "destination": "Mountain Pass",
      "route": "North trail",
      "departure_time": "2026-12-01 09:00",
      "expected_return": "2026-12-01 14:00"
    }
  ],
  "nextCursor": 42,
  "hasMore": false
}
```

An empty page returns `alerts: []`, `hasMore: false` and the cursor sent by the client (0 if omitted). Polling advances the cursor. To reload all currently visible alerts, start at 0. The list excludes completed or cancelled hikes and alerts acknowledged by the current employee. Hike times use Europe/Rome local time. `created_at` uses UTC.

## POST /api/hikes/alerts/:id/ack

Send an empty body or `{}`. The path ID is a positive safe integer. Acknowledging an existing alert returns `204 No Content`, including on repeated requests. An unknown alert returns `404`. An acknowledgement applies to the current employee and the specified alert, so a later threshold for the same hike remains visible.

Both endpoints return `400` for invalid input, `401` without a session, and `403` for a non-employee session.
