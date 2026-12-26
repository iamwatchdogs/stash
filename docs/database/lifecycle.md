# Retention and data transfer

[Database](../DATABASE.md) · [Data lifecycle](../requirements/lifecycle.md) · [Lifecycle acceptance](../requirements/acceptance/lifecycle.md)

## Trash and reminders

- **Delete.** Set `deleted_at` once on a live row. Preserve contents, links, pin, original timestamps and usage. Invalidate collection results after commit. Issue an in-memory Undo token bound to database generation, ID and that deletion event. Use a distinct event token even for two deletions in one clock tick. Revoke secret tokens on lock.
- **Undo or restore.** In one transaction recheck authorization, current deletion and the [exact retention deadline](../requirements/lifecycle.md#retention-and-restoration). Clear deletion only if still eligible. Reinstate searchable membership and metadata without adding a use. Consume the token and invalidate other actions for the event.
- **Purge.** Compute a UTC cutoff once per batch. Remove expired ordinary rows, FTS rows and orphaned associations transactionally. Delete expired secret ciphertext by deletion timestamp even while locked. Exclude expired records from reads and restore attempts even when cleanup fails. Retry on the next cleanup trigger and report failure.
- **Empty Trash.** Apply [authorization before counting](../requirements/lifecycle.md#permanent-deletion). Capture the entire eligible set including filtered-out rows. Recheck session and deletion events in the transaction. Require fresh confirmation on change.
- **Remind.** Check [eligible deadlines](../requirements/lifecycle.md#reminders) only after cleanup and while running. Exclude inaccessible records, serialize submissions and persist the local date only after successful generic OS submission.

## Snapshot

Use SQLite's online backup API to capture committed data including WAL changes and wrapped vault credentials. Write to a private temporary destination. Step in bounded groups, yield between groups and bound busy retries by a deadline. Close and validate the completed standalone snapshot before publishing it. On cancellation or failure remove only incomplete output. Rotate automatic copies only after success, preserving manual snapshots and the last usable copy.

## Replacement

1. Resolve the draft. Stage a separate copy of the candidate on the destination filesystem. Check application identity, supported version, expected schema, integrity, foreign keys, ID allocation and credential envelope bounds. Apply supported migrations to the staged copy and validate again. Keep the live collection intact on failure.
2. Obtain the [required replacement confirmation](../requirements/lifecycle.md#backup-and-portability). Stop admission, revoke the vault and owned clipboard, drain or roll back writes, advance database generation and close all connections. Clear Undo, history, cached orders and pending responses.
3. Preserve a verified recovery copy. Use a durable replacement marker recording the phase and corresponding files. Install the validated standalone database without mixing old WAL or shared-memory files with it. On interruption resolve the marker before ordinary open. Recover the old collection if installation cannot be verified. Preserve both candidates and block unsafe writes if recovery is ambiguous.
4. Reopen locked, purge overdue Trash and reload metadata before showing restored results. Retire recovery state only after successful validation. Explain that older backups may reintroduce permanently deleted records.

## Portability

Export only eligible notes and snippets, even when unlocked. Emit Stash JSON for round trips or Markdown for reading. Validate the complete JSON version, size bounds, types, fields and tags before writing. Reject secret records. Assign fresh local IDs, resolve canonical tags and write all items and search rows in one transaction. Invalidate affected views once after commit.

## Verify

Run lifecycle acceptance at either side of the deadline and at the exact instant. Force snapshot failure during rotation. Interrupt each replacement phase and reopen twice. Verify either the intact old collection or the complete replacement, never a mixture. Reject a malformed final import record without inserting earlier records. Confirm stale callbacks cannot act on reused IDs after replacement.
