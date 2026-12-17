# Overdue alert DAO contract
createOverdueAlertDao(db).createIfDue(hID, thresholdHours, nowMs?)
listDueCandidates(thresholdHours, nowMs?) returns ordered {hID, expected_return} rows.
Call createIfDue for each row; eligibility can change between calls.
Threshold: integer 2,3,4,5,6. nowMs is a trusted server clock, never request input.
Returns the inserted record, or null for duplicate/not due/completed/missing hike.
ValidationError on malformed arguments. The DAO owns BEGIN IMMEDIATE and must
not be called inside another transaction using the same connection.
SQLite serializes writers; UNIQUE(hID,threshold_hours) protects duplicate attempts.
A busy database error may be retried by the scheduler; do not convert it to success.
The DAO does not send email or expose an HTTP endpoint. The scheduler calls it
for each due threshold; the email worker consumes pending rows. Reading and
acknowledging alerts belong to other tasks. Recheck completion before actual send.
expected_return is Europe/Rome local time; alert metadata uses UTC ISO timestamps.
The scheduler checks once at startup and schedules the next check after the current one finishes.
It generates any missing due thresholds from +2h through +6h, including those reached during downtime.

## Email delivery

Enable overdue email with `OVERDUE_EMAIL_ENABLED=true` and `MAIL_MODE=smtp`, and set
`OVERDUE_WARDEN_EMAIL` to a single recipient. The default check interval is 60 seconds
and can be set with `OVERDUE_CHECK_INTERVAL_MS`. Closed hikes are excluded from mail delivery.
When overdue email is disabled, alerts continue to be created and the employee API remains available.
Open-hike alerts queued while email was off are eligible for delivery when it is enabled.

Workers claim one row at a time. A claim expires after at least 60 seconds and allows at least
10 seconds beyond the configured mail send timeout. Failed mail retries after 1, 5, 15 and 30
minutes, up to five attempts in total. The worker skips rows already recorded as sent. If the
process stops after SMTP accepts a message but before SQLite records it as sent, the message can
be sent again after the claim expires.
