# SQLite runtime

[Database](../DATABASE.md) · [Startup and shutdown](../requirements/lifecycle.md#startup-and-shutdown) · [Interrupted replacement](lifecycle.md#replacement)

## Ownership

Use a dedicated blocking Rust worker owning a bundled `rusqlite` connection. Accept typed commands through a bounded queue. Bind values and allowlist sort expressions. Reuse a bounded set of prepared statements. Close cursors before waiting for application input. Keep file I/O, indexing and credential derivation off the input thread.

Apply the [queue and generation contract](concurrency.md) at admission, execution and delivery. The process lock protects drafts, scheduled work, backup rotation and database replacement across instances. SQLite's file locks alone only coordinate database access. Never infer ownership from the existence of a lock file after a crash.

## Open and migrate

1. Resolve the local app directory. Acquire an exclusive OS-backed instance lock on a stable path outside the replaceable database. A second process must leave the collection untouched. Resolve interrupted replacement before deciding that the database is absent.
2. Create only on confirmed first use. For existing files check SQLite `application_id` and `user_version` before writes or journal changes. Reserve a fixed Stash ID in the first migration. Reject foreign files, unknown versions and downgrades without modifying the file.
3. Apply the [connection policy](#connection-policy) outside the migration transaction. Verify effective values and bundled FTS5 support on every supported build.
4. For an upgrade, preserve a verified snapshot first. Apply ordered migrations transactionally, rebuild affected derived data, validate constraints (including verifying `maintenance_state` has exactly row `id = 1` with valid `last_reminder_date` calendar date and non-negative `last_auto_backup_at`), and advance the version in the same commit. Roll back and block startup on missing/malformed `maintenance_state` rather than silently failing open. Keep the prior collection recoverable. Initialize identity and version atomically on first creation.
5. Start locked. Apply overdue retention before exposing results, load preferences and ordinary ranking metadata, then fetch the first page. Defer reminders and scheduled backups until usable. On resume check elapsed lock deadlines and retention before publishing any prior result.

Keep secret decryption, full-body loading, rendering, routine index rebuilds, full integrity scans and compaction off the normal startup path. Measure the time to the first usable page separately from deferred work.

## Connection policy

| Setting | Starting value | Operational reason |
| --- | --- | --- |
| `journal_mode` | WAL | Establish on the writable database and verify when opening other handles. Readers can coexist with a writer. |
| `synchronous` | FULL on writers | Preserve commit durability. NORMAL can lose recent commits on power loss. |
| `foreign_keys` | ON per connection | Enforce association integrity even during import and maintenance. |
| `recursive_triggers` | ON per connection | Ensure `BEFORE DELETE` triggers (such as `trg_vault_no_delete_with_secrets`) also fire on implicit `INSERT OR REPLACE` conflict deletes. |
| `secure_delete` | ON | Reduce ordinary remnants. Verify FTS behavior independently of this setting. |
| `mmap_size` | 0 | Contain the resident footprint observed in the mapped trial. |
| `page_size`, `cache_size` | SQLite defaults | Record actual values, often 4096-byte pages. Avoid rewriting existing files for speculative tuning. |
| `wal_autocheckpoint` | SQLite default | Track WAL growth and checkpoint progress outside the write hot path. |
| `busy_timeout` | Initially 1000 ms | Bound foreground contention. Include retries in the command deadline. |
| `trusted_schema`, loadable extensions | OFF, disabled | Keep schema execution restricted. Exercise migrations and FTS operations under these settings. |

Treat the timeout and hardening settings as integration choices. If WAL grows, find long-lived readers before changing thresholds. Attempt a passive checkpoint in idle time and record remaining frames. Avoid waiting on readers during every save. Clean shutdown can attempt maintenance after draining work. Correct recovery must also work after abrupt termination.

## Failure and exit

Use [failure contracts](errors.md) to decide whether to retry or stop. After process death preserve WAL sidecars with their database and let SQLite recover. Resolve interrupted maintenance, reopen locked and rebuild disposable state. An interrupted initial setup must yield either a complete recognized database or a recoverable initialization failure.

On normal quit resolve pending saves and the active draft first. Stay or failed Save keeps the session open. Once confirmed, stop admission, revoke the vault, clear owned sensitive clipboard data, finish or roll back transactions, stop maintenance, close handles and release the instance lock last. Leave no service running.

## Verify

Test first use, each supported upgrade, a failed migration, a newer schema, a foreign file and a second process. Kill the writer before and after commit. Reopen locked, compare the last acknowledged data, run integrity and foreign-key checks and confirm the instance lock is reusable. Exercise [exit and recovery](../requirements/acceptance/lifecycle.md).
