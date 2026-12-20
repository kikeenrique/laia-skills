# Finch import service

The worker reads validated rows from a local queue. A healthy worker reports
`ready` and updates its heartbeat every 15 seconds. The oldest queued row
should be under two minutes old.

After a deployment, two missed heartbeats trigger rollback. Pause intake in
the operations console, record the last completed row ID and select the
previous release. Keep the queue intact. Resume intake after two healthy
heartbeats and confirm processing continues from the next row.

If the worker remains unhealthy for one minute, keep intake paused and
escalate to the import service owner.
