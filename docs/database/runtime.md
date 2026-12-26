# SQLite runtime

[Database](../DATABASE.md) · [Startup and shutdown](../requirements/lifecycle.md#startup-and-shutdown) · [Interrupted replacement](lifecycle.md#replacement)

## Ownership

Use a dedicated blocking Rust worker owning a bundled `rusqlite` connection. Accept typed commands through a bounded queue. Bind values and allowlist sort expressions. Reuse a bounded set of prepared statements. Close cursors before waiting for application input. Keep file I/O, indexing and credential derivation off the input thread.

Serialize mutations. Reserve capacity for explicit writes, report backpressure and coalesce obsolete reads. Schedule maintenance in bounded steps. A snapshot may use its own short-lived connection. Add read workers only after measuring completed work and queue stalls on each supported OS.

Stamp commands with a database generation, advanced before replacement. Reject old commands before execution and old results before publication. Separately track the view request generation for reads, draft generation for edits and vault session for sensitive work. Lock revokes access immediately outside the queue.

## Open and migrate

1. Resolve the local app directory. Acquire an exclusive OS-backed instance lock on a stable path outside the replaceable database. A second process must leave the collection untouched. Resolve interrupted replacement before deciding that the database is absent.
2. Create only on confirmed first use. For existing files check SQLite `application_id` and `user_version` before writes or journal changes. Reserve a fixed Stash ID in the first migration. Reject foreign files, unknown versions and downgrades without modifying the file.
3. Enable foreign keys on every connection. Use WAL with `synchronous=FULL`, `secure_delete=ON`, disabled extension loading and `trusted_schema=OFF`. Verify effective settings and bundled FTS5 support. Start with mmap off, default page/cache sizes and automatic checkpoints. Use a bounded busy wait, initially one second. Avoid checkpointing each save.
4. For an upgrade, preserve a verified snapshot first. Apply ordered migrations transactionally, rebuild affected derived data, validate constraints and advance the version in the same commit. Roll back on failure. Keep the prior collection recoverable. Initialize identity and version atomically on first creation.
5. Start locked. Apply overdue retention before exposing results, load preferences and ordinary ranking metadata, then fetch the first page. Defer reminders and scheduled backups until usable. On resume check elapsed lock deadlines and retention before publishing any prior result.

## Failure and exit

| Condition | Required outcome |
| --- | --- |
| Busy or locked | Bound retries by a deadline. Retry a mutation only after establishing it did not commit. |
| Constraint, permission or disk failure | Roll back the affected transaction. Preserve recoverable input and report a safe action. |
| Uncertain commit | Reconcile against persisted identity and revision before retrying. Avoid duplicate inserts and usage increments. |
| Corruption or incompatible schema | Stop unsafe writes, preserve files and offer controlled recovery. Do not silently recreate the collection. |
| Unexpected process death | Let SQLite recover its journal. Preserve WAL sidecars with their database. Resolve interrupted maintenance and reopen locked. |

On normal quit resolve pending saves and the active draft first. Stay or failed Save keeps the session open. Once confirmed, stop admission, revoke the vault, clear owned sensitive clipboard data, finish or roll back transactions, stop maintenance, close handles and release the instance lock last. Leave no service running.

## Verify

Test first use, each supported upgrade, a failed migration, a newer schema, a foreign file and a second process. Kill the writer before and after commit. Reopen locked, compare the last acknowledged data, run integrity and foreign-key checks and confirm the instance lock is reusable. Exercise [exit and recovery](../requirements/acceptance/lifecycle.md).
