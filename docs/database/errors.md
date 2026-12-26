# Failure contracts

[Database](../DATABASE.md) · [Failure presentation](../design/preferences.md#failure-recovery) · [Exit acceptance](../requirements/acceptance/lifecycle.md)

Return a typed outcome with operation, safe category, retry eligibility and known commit state. Keep SQL bindings, paths containing private names, query text, titles, values, credentials and decrypted buffers out of logs and diagnostics. Map low-level failures at the storage boundary.

| Failure | Preserve | Recovery and completion check |
| --- | --- | --- |
| Busy or locked | Pending explicit work and original draft | Release conflicting cursors, bound the wait and retry only a known uncommitted operation. At deadline show Retry. |
| Disk full, read-only or denied access | Last committed state and recoverable input | Roll back. Identify the affected operation and safe corrective action. Retry after space or access returns. |
| Validation, constraint or stale revision | User input and newer committed record | Reject the edit and surface the field or conflict. Reconcile before a fresh attempt. |
| Commit result uncertain | Original intent and last known identity | Inspect durable state after reopening. If an increment or insert cannot be attributed uniquely, report uncertainty and avoid automatic replay. |
| Wrong PIN or cancelled unlock | Locked state and unrelated work | Clear temporary credentials. Apply cooldown only to failed attempts. |
| Authentication failure on a payload | Original ciphertext | Reject that operation, avoid overwriting the record and keep unrelated ordinary work usable. |
| Cancelled read or revoked session | Current authorized view | Silently drop obsolete results. Apply the required lock feedback once. |
| Unsupported schema, corruption or unsafe recovery | Original files and any recovery copy | Block unsafe access, explain the recovery options and verify a compatible copy before resuming. |
| Backup failure | Manual copies and last usable automatic snapshot | Remove incomplete output and report failure without rotation. |
| Replacement failure | Previous database and recovery marker | Resolve the durable phase before reopening. Never guess between ambiguous candidates. |

Inject each failure at admission, execution or publication as applicable. Verify the resulting draft, previous record, search membership, counters and retry behavior. A failed scheduled backup permits ordinary editing. A failed explicit save blocks the pending exit. A failure to establish storage integrity blocks further unsafe work.
