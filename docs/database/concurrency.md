# Scheduling and cancellation

[Database](../DATABASE.md) · [Runtime](runtime.md#ownership) · [Save ordering](writes.md) · [Lock races](vault.md#lock-races)

## Queue contract

Use a bounded channel into one worker. Return admission or a typed busy outcome promptly. Never hold a transaction open across a confirmation, clipboard call or rendering callback.

| Operation | When the queue fills or state changes | Completion |
| --- | --- | --- |
| Lock | Revoke access outside the queue. Cancel sensitive work and prevent further admission for that session. | No late result, count, error or suggestion reveals revoked data. |
| Explicit save | Reserve capacity or retain the draft and report failure to enqueue. Never merge away an accepted explicit save. | Deliver a commit receipt or a recoverable error. |
| Autosave | Replace only a pending superseded revision of the same draft. Wait for an in-flight write before taking its successor's base revision. | Clear dirty state only for the committed generation. |
| Search | Keep the latest request per view. Interrupt a running read only if its connection still belongs to that read. | Drop stale responses even when interruption failed. |
| Preview and tag lookup | Coalesce by selection or field. Invalidate on navigation and lock. | Validate identity and generation before presentation. |
| Backup and purge | Yield between bounded steps. Preserve fairness for user commands. | Publish only complete snapshots. Hide expired rows even while cleanup is pending. |
| Restore or quit | Resolve the draft first. Close admission, drain required writes, cancel disposable work and release connection owners. | Replace or exit only after exclusive ownership is established. |

## Generation checks

Capture only the relevant tokens. The database generation invalidates **all** work after replacement, even if the same numeric ID exists. A request generation tracks view changes. A draft generation tracks edits in memory. A stored revision guards conflicting writes. The vault generation revokes access across lock and re-unlock.

A stale preview can be discarded wholesale. A committed save with a stale view still updates the current database's metadata. Suppress its navigation side effect. For a revoked session discard private projections and reconstruct them on the next authorized load. Never replay a mutation because the application missed the receipt.

## When to add a reader

First profile time in the queue separately from SQL time. Limit projections and transactions, split maintenance and suppress obsolete searches. If completed interactive reads still miss budget during writes, try one dedicated read-only connection with the same snapshot and authorization rules. Release snapshots quickly to avoid holding WAL frames. Add another reader only after repeating the comparison.

For each worker configuration, run identical offered work and record accepted, completed, cancelled, superseded and failed operations separately. Require progress for the last request after typing stops. Compare completed reads, write p95/p99, queue age and peak memory on Windows as well as Unix. The [actor trial](evidence.md) completed too few reads to establish an equivalent-work win.
