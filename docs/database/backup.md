# Backup, restore and portability

[Database](../DATABASE.md) · [Data lifecycle](lifecycle.md) · [Backup and portability](../requirements/lifecycle.md#backup-and-portability) · [Data preferences](../design/preferences.md#data) · [Lifecycle acceptance](../requirements/acceptance/lifecycle.md)

The [lab report](evidence.md) covers backup stepping on revision `cc50470`. The replacement protocol, recovery marker and interchange format below are proposed v1 designs. Test them independently before shipping.

## Online backup and stepping

### Standalone snapshot contract

Capture committed database state—including committed WAL frames and wrapped `vault` credentials—using SQLite's online backup API. Never copy only the live main database file while WAL may hold committed frames. Produce a **standalone** SQLite file (`journal_mode=DELETE`, no `-wal`/`-shm` sidecars required).

### Lab H6 evidence and correction

In `stash-sqlite-lab`, code inspection showed that both benchmarked backup modes already looped through SQLite backup pages:

| Mode | Implementation (`transfer.rs`) | Pages/step | Yield & retry | Deadline |
| --- | --- | ---: | --- | --- |
| `Whole` (`transfer::backup`) | `rusqlite` `Connection::backup` (`NO_PROGRESS`) | `100` | None; returns immediately on `Busy`/`Locked` | None |
| `Incremental` (`transfer::incremental`) | `Backup::new` loop | `64` | `yield_now()` on `More`; up to `64` retries (`5 ms` sleep) on `Busy`/`Locked` | `10 s` |

**Measured (lab `cc50470`, `10` CI cells, `incremental` vs. `whole`):**

- `h6_save_p95_ratio_incremental_vs_whole`: median `0.939` (`0.665–1.124`).
- `save_during_backup` p95 ratio: median `0.872` (`0.279–1.165`).
- `h6_backup_p95_ratio_incremental_vs_whole`: median `1.159` (`0.410–3.607`).
- Variant `backup` (`n = 1`) ratio: `0.97×` (`0.75–4.61×`); `save` p95 ratio: `1.36×` (`0.08–9.67×`).

Choose bounded yielding steps for cancellation, busy retries, elapsed-time limits and writer progress. The trial gives no consistent speed guarantee.

### Proposed v1 stepping algorithm (Design proposal v1)

1. Open a short-lived source connection (or coordinate on the read snapshot handle) and create a private temporary file (`0600`/owner-only permissions where supported) in the **same directory and filesystem** as the final backup path.
2. Create `Backup::new(&source, &mut dest)` and loop:
   - Check cancellation and a monotonic deadline before each step. Start with 64 pages per step and 64 consecutive busy retries, sleeping up to 5 ms within the remaining deadline. Calibrate the lab's 10 s deadline on large collections and slow storage.
   - `StepResult::Done` → proceed to validate and publish.
   - `StepResult::More` → reset consecutive retry count to `0` and yield (or apply short back-off when contention is observed) so foreground saves progress.
   - `StepResult::Busy | StepResult::Locked` → increment retry count; abort cleanly if retries or deadline expire.
   - Any other result → abort with a redacted error.
3. Drop the `Backup` handle and destination connection, reopen the temporary snapshot to convert `PRAGMA journal_mode=DELETE` (so the snapshot is standalone with no sidecar files), close it, then reopen read-only (`trusted_schema=OFF`) to validate:
   - `PRAGMA application_id` and `PRAGMA user_version` match expectations.
   - `PRAGMA integrity_check` returns `ok`.
   - Explicit `CHECK` invariants pass (mandatory under `trusted_schema=OFF`; see [restore validation](#phase-0-stage-and-validate)).
   - `PRAGMA foreign_key_check` returns zero rows.
   - `maintenance_state` high-water allocator is `>=` every live/trashed ID and `items`/`secrets` IDs are disjoint.
   - `item_fts` row IDs match `items` row IDs.
   - `vault` row (if present) passes [credential envelope bounds](vault.md#credential-envelope) without allocating Argon2id memory.
4. `fsync` the validated snapshot file, atomically publish via non-clobber rename (`persist_noclobber` or platform equivalent), and `fsync` the parent directory on POSIX.

## Rotation and failure handling

- **Incomplete output.** On cancellation, deadline expiration, busy exhaustion, I/O error, disk-full, or validation failure, remove **only** the incomplete temporary file. Leave all existing manual backups and previous usable automatic snapshots intact. Report a safe redacted error (persistent dismissible notification for failed scheduled backups per [Failure recovery](../design/preferences.md#failure-recovery)).
- **Manual vs. automatic namespace (Design proposal v1).** Automatic scheduled backups default to off (daily initial choice or weekly while the app is running, configurable directory, default retention `5`). Use distinct filename prefixes or manifest metadata (e.g., `stash-auto-<utc>-<seq>.db` vs. `stash-manual-<utc>.db`) so rotation can never delete a manual backup or a user-selected file. Persist `maintenance_state.last_auto_backup_at` only after a validated snapshot is published.
- **Rotation order.** Prune oldest automatic backups exceeding the configured retention count **only after** the new automatic snapshot is validated, `fsync`ed, and published. If backup creation fails, skip rotation so the last usable automatic snapshot is always preserved. Keep at least `1` usable automatic snapshot even if retention is misconfigured or pruning hits a partial filesystem error (log safe error and keep valid copies).

## Exclusive restore

Restore replaces the active collection completely. Never overwrite a live WAL-mode database in place via `Backup::step(-1)` while UI readers, background tasks, or stale `-wal`/`-shm` sidecars might remain active (the lab's `transfer::restore` used `Backup::step(-1)` only inside an isolated single-process test harness). Use the staged exclusive file-replacement protocol below (**Design proposal v1**).

### Durable replacement marker (Design proposal v1)

Store a small versioned JSON marker file (for example, `restore.marker.json`) in the app data directory **beside** the OS instance lock and **outside** the replaceable database path. Write every phase transition to a temp file, `fsync`, atomically rename over the marker, and `fsync` the directory on POSIX. Record:

- `marker_version` (`1`), `attempt_id` (unique per restore), `phase`
- `live_db_path`, `staged_db_path`, `recovery_db_path`, `quarantine_dir`
- File byte sizes and SHA-256 digests of `staged_db_path` and `recovery_db_path` once written

Resolve any existing marker in [runtime startup](runtime.md#open-and-migrate) before normal open. Derive allowed paths from the configured data directory and a validated attempt ID. Reject unknown phases, mismatched paths, traversal, symlinks and reparse points before moving or deleting anything. Treat digests as consistency checks only. On ambiguity preserve all candidates and stop automatic cleanup.

### Phase 0: Stage and validate

Leave the live collection running and untouched:

1. Resolve any unsaved active draft first ([draft exit rules](../requirements/items.md#leaving-or-continuing-a-session)).
2. Accept a completed standalone snapshot only. Reject live files and candidates dependent on sidecars. Copy into private staging on the destination filesystem. Disable extension loading and check the schema for the declared version before reading application tables. Apply version-specific checks before migration and the full current checks afterward.
3. Open the staged copy read-only with `PRAGMA trusted_schema=OFF` and validate in one read snapshot:
   - `PRAGMA application_id` matches Stash's reserved ID (reject foreign files).
   - `PRAGMA user_version` is a supported version (reject unknown versions and downgrades).
   - Expected tables/indexes match that version's schema.
   - `PRAGMA integrity_check` returns `ok`.
   - **Explicit `CHECK` and invariant queries** run manually (lab `transfer.rs` confirmed that `PRAGMA integrity_check` skips `CHECK` expressions when `trusted_schema=OFF`).
   - `PRAGMA foreign_key_check` returns zero rows.
   - High-water ID allocator (`maintenance_state`) is `>=` every `items.id` and `secrets.id`, with disjoint IDs across both tables.
   - `item_fts` row IDs match `items` row IDs (ordinary live and trashed rows).
   - `vault` row (if present) satisfies [credential envelope bounds](vault.md#credential-envelope) before any Argon2id allocation.
4. If the staged copy has an older supported `user_version`, apply ordered migrations transactionally to the **staged copy only**, convert to standalone `journal_mode=DELETE`, and re-run step 3 validation.
5. On any failure or cancellation, delete the staging copy and keep the live collection intact.

### Phase 1: Confirm, quiesce and bump generation

1. Present the exact required confirmation text:
   > “This backup replaces current data. Previously deleted items can return. Items already past their Trash deadline will be removed immediately.”
   If the user cancels, delete the staging copy and resume normal operation.
2. On confirmation, stop admitting new DB commands and maintenance work.
3. Immediately revoke the vault session, zeroize owned DEK/buffers/`secret_meta`, discard secret drafts and Undo actions, clear owned clipboard, clear Back history and `cached_order`, and drop pending responses.
4. Drain or roll back active writes.
5. **Advance `db_generation`** so no stale callback, Undo token, or queued command can act on reused item IDs after replacement.
6. Close **all** SQLite connections (writer, readers, snapshot handles).

### Phase 2: Preserve recovery copy

Write marker `phase = "preserving"`. Under exclusive ownership, open a short-lived backup source on the old database. Capture a standalone recovery copy including committed WAL frames into `recovery_db_path`. Validate it, close every handle, sync the copy, record its size and digest, then advance to `preserved`. Keep the old collection in place if any step fails.

### Phase 3: Quarantine old files and install staged DB

Write marker `phase = "installing"`.

1. Move the old live DB **and** its `-wal` and `-shm` sidecars (if present) together into `quarantine_dir`. Never leave an old `-wal` or `-shm` file beside the incoming standalone database.
2. Atomically rename `staged_db_path` onto `live_db_path` and `fsync` the parent directory on POSIX.
3. Confirm no stale `-wal`/`-shm` exists beside `live_db_path`. Verify `live_db_path` size/digest matches the staged metadata.
4. Advance marker to `phase = "installed"`.

### Phase 4: Reopen locked, validate and purge

Write marker `phase = "verifying"`.

1. Open `live_db_path` **locked** (never inherit an unlocked session) under standard [runtime settings](runtime.md#open-and-migrate).
2. Re-verify `application_id`, `user_version`, integrity, explicit `CHECK` invariants, foreign keys, and credential envelope bounds.
3. Run overdue Trash purge (`deleted_at <= now_utc_ms - 2_592_000_000`) while locked **before** displaying any restored results.
4. Reload preferences, `maintenance_state`, and `plain_meta` before publishing the first workspace view.
5. Advance marker to `phase = "verified"`.

### Phase 5: Retire recovery state

Delete `recovery_db_path`, `quarantine_dir`, and any leftover staging file. `fsync` directory on POSIX. Remove the replacement marker last. Inform the user that older independent backups can still retain previously deleted records.

## Crash recovery matrix

Every reopen runs this resolution **under the OS instance lock** before normal open, and must be **idempotent** across repeated crashes/reopens:

| Marker phase at crash | Disk state | Reopen action |
| --- | --- | --- |
| No marker | Normal live DB (plus any leftover `.tmp` staging file) | Ignore/remove orphaned staging temp file only; open live DB normally (locked). |
| `preserving` | Live DB untouched; `recovery_db_path` absent or partial | Discard partial `recovery_db_path` and `staged_db_path`; delete marker; open live DB locked. |
| `preserved` | Live DB untouched; verified `recovery_db_path` and `staged_db_path` exist | Safe rollback: discard `staged_db_path` and `recovery_db_path` (or keep recovery copy if operator inspects); delete marker; open live DB locked. |
| `installing` (live DB still matches old DB / sidecars still intact) | Move never completed | Discard `staged_db_path` and partial quarantine; ensure old `-wal`/`-shm` stay paired with old DB; delete marker; open old DB locked. |
| `installing` (old DB moved, `live_db_path` missing or partial) | Swap interrupted mid-move | Isolate all partial files and sidecars. Install a copy of the verified standalone recovery snapshot. Keep the original recovery copy and marker until the old collection verifies. |
| `installing` (`live_db_path` matches `staged_db_path` digest, no stale sidecars) | Rename completed before marker flush | Treat as `installed` and proceed to Phase 4 (`verifying`). |
| `installed` or `verifying` | Candidate installed, recovery copy preserved | Repeat Phase 4. If validation fails, close handles and isolate the candidate with its own sidecars before reinstalling a copy of the verified recovery snapshot. Verify the old collection and report failure. |
| `verified` | `live_db_path` already validated and purged; leftovers may remain | Idempotently run Phase 5 cleanup and delete marker. |
| **Ambiguous** (corrupt marker, missing/mismatched digests on *both* live and recovery files, or stale sidecars mixed with candidate) | Cannot prove which file is intact | **Preserve all files untouched, block unsafe writes, never recreate an empty database**, and present the fatal recovery dialog ([Failure recovery](../design/preferences.md#failure-recovery)) with safe diagnostics and Quit. |

## Export contract

Ordinary notes and snippets **only**, even while the vault is unlocked. Export of secrets (plaintext or encrypted bundles) is [deferred post-v1](../FUTURES.md). Export never reads or writes `secrets`.

- **Scope.** One selected note or snippet, or all eligible (non-deleted, non-secret) notes and snippets.
- **Formats.**
  - **Stash JSON** (versioned, deterministic round-trip): top-level `{ "format": "stash-export", "version": 1, "items": [ ... ] }`.
  - **Markdown** (human reading): clean document with heading/metadata frontmatter or readable sections; not an import format in v1.
- **Field allowlist (Design proposal v1).**

| Field | Stash JSON export | Notes |
| --- | --- | --- |
| `kind` | Included (`"note"` or `"snippet"`) | Reject any other value. |
| `title`, `description`, `body`, `language` | Included verbatim | Note language is `"markdown"`. |
| `tags` | Included as canonical display strings | Preserves stored casing. |
| `pinned` | Included (`true` / `false`) | Boolean. |
| `created_at`, `updated_at` | Included (integer UTC ms) | Optional on import validation (`updated_at >= created_at`). |
| `id`, `deleted_at`, `revision`, `usage_count`, `frequency_score` | Excluded | Import always assigns fresh local IDs, `revision = 1`, `usage_count = 0`; never export Trash or secrets. |

- **Atomic write and privacy.** Write to a temp file in the destination directory, `fsync`, and atomically rename into place so failure or cancellation leaves no truncated output. Redact paths/contents from logs and error diagnostics.

## Import contract

Support **Stash JSON** only (ordinary notes and snippets; secret import and Markdown import are outside v1).

1. **Complete pre-write validation (zero DB writes on any failure).** Read and validate the **entire** file before opening a write transaction:
   - Enforce bounded file size and item count (Design proposal v1: reject runaway inputs before full deserialization).
   - Valid UTF-8 JSON with strict schema (`deny_unknown_fields`).
   - Exact `format == "stash-export"` and supported `version == 1`.
   - For **every** record (including the final record):
     - `kind` in `["note", "snippet"]` — explicitly reject `"secret"` or unknown kinds.
     - Valid title/body rule per [titles and tags](../requirements/items.md#titles-and-tags) (nonblank title or non-whitespace body; validate length/types).
     - Snippet `language` nonblank; note `language` normalized to Markdown (or rejected if incompatible).
     - Every tag passes trimming, 1–64 Unicode code-point bound, and no within-item duplicates under the single versioned canonicalization rule.
     - Valid timestamp types and `updated_at >= created_at` (if provided).
2. **Single atomic write transaction.** If every record passes:
   - Allocate **fresh local IDs** from `maintenance_state` high-water mark (ignore any external IDs).
   - Resolve canonical tags against `tags.normalized_name` (reusing the first accepted `display_name` spelling) and insert new tags as needed.
   - Insert `items`, `item_tags`, and `item_fts` rows together (with `deleted_at = NULL`, `revision = 1`, `usage_count = 0` — Design proposal v1; use validated timestamps or sampled import UTC instant if omitted).
   - Roll back **every** record on any constraint or I/O failure.
3. **Post-commit refresh and errors.** Invalidate `plain_meta`, `cached_order`, tag/language suggestions, and active views **once** after commit. Report validation failures using the failing record index and safe reason code (e.g., `unsupported_kind`, `invalid_tag_length`, `malformed_json`), **never** echoing record titles, bodies, or tags.

## Verify

1. **Stepping and contention.** Run online backup during concurrent writes, forced `Busy`/`Locked`, cancellation mid-step, and deadline expiration. Confirm committed WAL frames and wrapped `vault` credentials appear in the standalone snapshot, `journal_mode=DELETE` holds, and incomplete temp files are deleted without affecting prior snapshots.
2. **Rotation.** Exceed automatic retention (`5`), then force a scheduled backup failure. Confirm all manual backups and the last usable automatic copy survive, and `last_auto_backup_at` does not advance on failure.
3. **Restore validation.** Reject foreign files, unknown/newer `user_version`, bad `CHECK` invariants (verifying manual checks run under `trusted_schema=OFF`), mismatched FTS row IDs, invalid allocator high-water marks, and crafted `vault` rows with excessive KDF bounds *before* Argon2id allocation. Verify supported older backups migrate in staging only and fail cleanly without modifying the live DB.
4. **Crash recovery.** Interrupt every phase in the [crash recovery matrix](#crash-recovery-matrix) (including mid-move in Phase 3 with `-wal`/`-shm` present, Phase 4 failure after candidate copy, and ambiguous dual-mismatch). Reopen **twice** per case. Verify either the intact old collection or the complete replacement—never a mixture or mixed WAL sidecars.
5. **Post-restore state.** Back up a committed WAL change and a trashed item; delete an active item after backup; advance past the trashed item's 720h deadline. Confirm cancel and corrupt input keep live data intact. Confirm valid restore returns the active item, purges overdue Trash before display, reopens locked, clears owned clipboard, and prevents stale callbacks from acting on reused IDs after `db_generation` advances.
6. **Portability.** Export one and all ordinary items as Stash JSON and Markdown while the vault is **unlocked**; verify zero secrets appear. Round-trip Stash JSON. Test a valid batch whose **final** record is malformed (or has `kind: "secret"` or a duplicate/65-code-point tag) and verify **zero** records are inserted. Confirm error text excludes imported contents.
