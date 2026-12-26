# Retention and data transfer

[Database](../DATABASE.md) · [Data lifecycle](../requirements/lifecycle.md) · [Lifecycle acceptance](../requirements/acceptance/lifecycle.md) · [Backup, restore and portability](backup.md)

## Trash and reminders

### Trash timeline

Trash retention uses exact elapsed UTC milliseconds: **`720 hours` = `30 × 24 × 3_600_000 = 2_592_000_000 ms`** from `deleted_at` (never local calendar months or DST-adjusted wall-clock days).

| Milestone (relative to `deleted_at`) | State and required behavior |
| --- | --- |
| `T = 0` (`deleted_at = now_utc_ms`) | Row moves to Trash (`deleted_at` set once on a live row). Exclude from ordinary browsing/search. Emit 5-second Undo toast. |
| `T = 0` to `+5 s` display | Undo remains available for 5 seconds of **visible display** (timer starts at first display, not queue insertion). At most 3 toasts visible; overflow queues in arrival order; never evict an active Undo. Secret Undo revokes immediately on vault lock. |
| `T >= deadline - 72 h` (final 3 days) | Show muted retention warning on Trash cards when card indicators are enabled, regardless of OS reminder settings. |
| `T >= deadline - threshold` (`1`, `3` default, or `7` days) | Item becomes eligible for the daily generic OS reminder (if reminders are enabled and item is accessible). |
| `T < deleted_at + 720 h` | Restorable via authorized Undo or Trash **Restore**. |
| `T >= deleted_at + 720 h` | **Expired** at the exact instant. Exclude immediately from reads and reject restore attempts even if purge has not finished or failed. Purge deletes ordinary rows, FTS rows, orphaned associations, and locked secret ciphertext by `deleted_at`. |

### Delete, Undo and restore

- **Delete.** Sample UTC time once per operation and set `deleted_at` on a live row. Preserve content, tag links, pin, original `created_at`/`updated_at`, `usage_count`, and ordinary FTS membership (so Trash can search deleted bodies). Advance the ordinary `revision`, invalidate collection caches/orders after commit, and issue an in-memory Undo token bound to `(db_generation, item_id, deletion_event_token)`. Generate a distinct `deletion_event_token` (e.g., monotonic counter or random token) even when two deletions occur inside the same millisecond or after a clock rollback. Revoke visible and queued secret Undo tokens immediately on vault lock; unlocking never revives them.
- **Undo or restore.** In one transaction, recheck authorization (unlocked vault for secrets), `db_generation`, current `deleted_at` matching the deletion event (for Undo), and `now_utc_ms < deleted_at + 2_592_000_000`. Clear `deleted_at` only if still eligible. Reinstate searchable membership and metadata (`plain_meta` or `secret_meta`) **without** adding a use or advancing `updated_at`. Consume the Undo token and invalidate any other queued action referencing that event. Reject stale Undo after a prior restore, purge, replacement, or later deletion. On **Restore** stay in Trash; on **Undo** keep the originating Home/Search/Preview context when the item still qualifies ([restoration UX](../requirements/lifecycle.md#retention-and-restoration)).

### Purge and Empty Trash

- **Purge.** Sample one UTC cutoff (`cutoff = now_utc_ms - 2_592_000_000`) per batch. Run before exposing results on launch, on resume (including after sleep across the deadline or local clock offset changes), periodically while running, and before every restore. Delete expired ordinary rows (`items`), matching `item_fts` rows, and orphaned `item_tags`/`tags` transactionally. Delete expired `secrets` rows directly by `deleted_at <= cutoff` **even while locked**, without decrypting payloads. Advance or preserve the high-water ID allocator (`maintenance_state`)—never recycle purged IDs. If cleanup fails, still filter `deleted_at > cutoff` on every read and restore check, report the failure safely, and retry on the next cleanup trigger.
- **Empty Trash.** Follow the [locked-vault-blind authorization sequence](../requirements/lifecycle.md#permanent-deletion):
  1. If a configured vault exists and is locked, block Empty Trash identically whether Trash holds zero items, ordinary-only items, or mixed items. Never query or reveal hidden counts. Skip auth only when no vault is configured.
  2. When authorized, capture the **entire** eligible Trash set (including items hidden by active search or filters) along with each row's deletion event identity, and show the total count and hidden-by-filter warning.
  3. Recheck `db_generation`, `vault_session_id` (if configured), and deletion event identities inside the delete transaction. Invalidate the confirmation dialog immediately on vault lock. If the eligible set changed before commit, abort deletion and require fresh confirmation. Cancellation deletes nothing.

### Reminders

Check [eligible deadlines](../requirements/lifecycle.md#reminders) only while the app is running and **after** purge cleanup completes (no background daemon/service):

- **Triggers.** **Launch** mode (default) checks once after startup cleanup and the first usable window. **While running** mode checks at that same point, after resume, and at the next threshold crossing or local midnight. Coalesce simultaneous checks into one run.
- **Privacy and eligibility.** Exclude overdue items (`deleted_at <= cutoff`), exclude locked secrets when the vault is locked (never reveal whether deleted secrets exist), and exclude secret expiry entirely (expiry emits no OS notification). Recheck deadlines and access right before submission.
- **Suppression and delivery.** Serialize notification submissions. Keep the payload generic (for example, *“Items in Trash will be permanently deleted soon.”*) with no titles, tag names, counts of locked items, or values. Persist `maintenance_state.last_reminder_local_date` (local calendar date, distinct from UTC instants) **only after** a successful generic OS submission; suppress further submissions for that local calendar day across restarts and mode switches. Permission denial shows settings guidance without blocking cleanup or re-prompting on launch. On notification activation, open Trash and recheck access.

## Snapshot

Capture committed SQLite state—including WAL frames and wrapped `vault` credentials—with SQLite's online backup API in bounded yielding steps on a private temporary file in the destination directory, validate the standalone snapshot, and rotate automatic copies only after verified publish.

See [Online backup and stepping](backup.md#online-backup-and-stepping) and [Rotation and failure handling](backup.md#rotation-and-failure-handling) for exact lab H6 evidence, stepping parameters, retry/deadline bounds, and rotation rules.

## Replacement

Replace the live database exclusively through a staged, pre-validated standalone copy, explicit user confirmation, full quiesce + `db_generation` bump, durable phase marker, quarantined old DB + sidecar swap, locked reopen with overdue Trash cleanup, and safe recovery on interruption at any phase.

High-level phases (full contract, marker state, and recovery table in [Exclusive restore](backup.md#exclusive-restore) and [Crash recovery matrix](backup.md#crash-recovery-matrix)):

1. Resolve the active draft. Stage and validate a separate candidate copy (including migrations and explicit `CHECK` invariants under `trusted_schema=OFF`) while leaving the live collection untouched.
2. Obtain the [required replacement confirmation](../requirements/lifecycle.md#backup-and-portability). Stop admission, revoke vault and owned clipboard, drain/roll back writes, advance `db_generation`, close all connections, and clear Undo, history, cached orders, and pending responses.
3. Preserve a verified recovery copy, advance the durable replacement marker through each phase, and install the standalone database without mixing old `-wal`/`-shm` sidecars. Recover or preserve both candidates if ambiguous.
4. Reopen locked, purge overdue Trash, and reload metadata before showing restored results. Retire recovery state only after validation passes. Warn that older backups may reintroduce permanently deleted records.

## Portability

Ordinary notes and snippets only (even when unlocked); secret export and import are [deferred post-v1](../FUTURES.md). Export Stash JSON (round-trip) or Markdown (reading). Import Stash JSON with complete pre-write validation, strict rejection of secrets and malformed records, fresh local IDs, canonical tag resolution, and a single write transaction.

See [Export contract](backup.md#export-contract) and [Import contract](backup.md#import-contract) for field allowlists, validation rules, transaction semantics, and error redaction.

## Verify

Run [lifecycle acceptance](../requirements/acceptance/lifecycle.md) plus the transfer checks in [backup.md#verify](backup.md#verify):

1. Test Trash deletion from Home, Search, and Preview; verify body search for Relevance in Trash, no Frequency option, no usage bump on Trash copy/open, and original order/timestamps restored at a fixed instant.
2. Trigger four rapid deletions; verify separate 5-second Undo timers starting at display (max three visible, overflow queued), distinct tokens even inside the same millisecond, and immediate revocation of secret Undo on lock with no auto-restore on unlock.
3. Test Empty Trash locked against empty/ordinary/mixed bins (identical blocking, no count query), unlocked with hidden-by-filter items, lock before commit, and set change before commit.
4. Test restoration at `deadline - 1 ms` (succeeds) and `deadline` exact instant (fails). Cross the deadline while running, asleep, and closed (including local clock offset changes). Simulate purge failure and confirm overdue rows stay excluded and the error surfaces.
5. Verify reminders: off by default, one generic submission per local calendar day across restarts and mode switches, re-check at local midnight, permission denial without re-prompting, locked-only secrets produce no reminder, secret expiry produces no reminder, and `last_reminder_local_date` persists only after successful submission.
