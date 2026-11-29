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
Historical thresholds can be inserted after downtime; recovery policy is a team decision.