# Backup, restore and portability

[Database](../DATABASE.md) · [Data lifecycle](lifecycle.md) · [Backup and portability](../requirements/lifecycle.md#backup-and-portability) · [Data preferences](../design/preferences.md#data) · [Lifecycle acceptance](../requirements/acceptance/lifecycle.md)

## Online backup and stepping

### Standalone snapshot contract

Capture committed database state—including committed WAL frames and wrapped `vault` credentials—using SQLite's online backup API. Never copy only the live main database file while WAL may hold committed frames. Produce a **standalone** SQLite file (`journal_mode=DELETE`, no `-wal`/`-shm` sidecars required).

### Stepping algorithm

See [backup measurements](evidence.md#backup-measurements) for host-to-host latency variance; use bounded yielding steps for cancellation, retry limits, elapsed-time caps, and foreground writer progress.

1. Open a short-lived source connection (or coordinate on the read snapshot handle) and create a private temporary file (`0600` / owner-only permissions where supported) in the **same directory and filesystem** as the final backup path.
2. Create `Backup::new(&source, &mut dest)` and loop:
   - Check cancellation and a monotonic deadline before each step. Use `64` pages per step and up to `64` consecutive busy retries, sleeping up to `5 ms` within the remaining monotonic deadline (starting deadline `10 s`; calibrate on large collections and slow storage).
   - `StepResult::Done` → proceed to validate and publish.
   - `StepResult::More` → reset consecutive retry count to `0` and yield (or apply short back-off under contention) so foreground saves progress.
   - `StepResult::Busy | StepResult::Locked` → increment consecutive retry count; abort cleanly if `64` retries or the monotonic deadline expire.
   - Any other result → abort with a redacted error.
3. Drop the `Backup` handle and destination connection, reopen the temporary snapshot to convert `PRAGMA journal_mode=DELETE`, close it, then reopen read-only (`trusted_schema=OFF`) to validate:
   - `PRAGMA application_id` and `PRAGMA user_version` match expectations.
   - `PRAGMA integrity_check` returns `ok`.
   - Explicit `CHECK` and cross-table invariants pass (mandatory for non-trusted/UDF `CHECK` expressions and app invariants; see [restore validation](#phase-0-stage-and-validate)).
   - `PRAGMA foreign_key_check` returns zero rows.
   - `maintenance_state.last_item_id` is `>=` every live/trashed `items.id` and `secrets.id`, and `items.id` and `secrets.id` are disjoint.
   - `item_fts` row IDs match `items.id`.
   - `vault` row (if present) passes [credential envelope bounds](vault.md#credential-envelope) without allocating Argon2id memory.
4. `fsync` the validated snapshot file, atomically publish via non-clobber rename (`persist_noclobber` or platform equivalent), and `fsync` the parent directory on POSIX.

## Rotation and failure handling

- **Incomplete output.** On cancellation, deadline expiration, busy exhaustion, I/O error, disk-full, or validation failure, remove **only** the incomplete temporary file. Leave all existing manual backups and previous usable automatic snapshots intact. Report a safe redacted error (persistent dismissible notification for failed scheduled backups per [Failure recovery](../design/preferences.md#failure-recovery)).
- **Manual vs. automatic namespace.** Automatic scheduled backups default to off (daily initial choice or weekly while the app is running, configurable directory, default retention `5`). Use distinct filename prefixes (`stash-auto-<utc>-<seq>.db` vs. `stash-manual-<utc>.db`) or manifest metadata so rotation never deletes a manual backup or user-selected file. Persist `maintenance_state.last_auto_backup_at` only after a validated snapshot is published.
- **Rotation order.** Prune oldest automatic backups exceeding the configured retention count **only after** the new automatic snapshot is validated, `fsync`ed, and published. On backup failure, skip rotation so the last usable automatic snapshot is always preserved. Keep at least `1` usable automatic snapshot even if retention is misconfigured or pruning hits a partial filesystem error (log safe error and keep valid copies).

## Exclusive restore

Restore replaces the active collection completely. Never overwrite a live WAL-mode database in place via `Backup::step(-1)` while UI readers, background tasks, or stale `-wal`/`-shm` sidecars may remain active. Use the staged exclusive file-replacement protocol below.

### Durable replacement marker

Store a versioned JSON marker file (`restore.marker.json`) in the app data directory **beside** the OS instance lock and **outside** the replaceable database path. Write every phase transition to a temp file, `fsync`, atomically rename over the marker, and `fsync` the parent directory on POSIX. Record:

- `marker_version` (`1`), `attempt_id` (unique per restore), `phase`
- `live_db_path`, `staged_db_path`, `recovery_db_path`, `quarantine_dir`
- File byte sizes and SHA-256 digests of `staged_db_path` and `recovery_db_path` once written

Resolve any existing marker in [runtime startup](runtime.md#open-and-migrate) before normal open. Derive allowed paths from the configured data directory and a validated `attempt_id`. Reject unknown phases, mismatched paths, traversal, symlinks, and reparse points before moving or deleting anything. Treat digests as consistency checks only. On ambiguity preserve all candidates and stop automatic cleanup.

### Phase 0: Stage and validate

Leave the live collection running and untouched:

1. Resolve any unsaved active draft first ([draft exit rules](../requirements/items.md#leaving-or-continuing-a-session)).
2. Accept a completed standalone snapshot only. Reject live files and candidates dependent on sidecars. Copy into private staging on the destination filesystem. Disable extension loading and check the schema for the declared version before reading application tables. Apply version-specific checks before migration and full current checks afterward.
3. Open the staged copy read-only with `PRAGMA trusted_schema=OFF` and validate in one read snapshot:
   - `PRAGMA application_id` matches Stash's reserved ID (reject foreign files).
   - `PRAGMA user_version` is a supported version (reject unknown versions and downgrades).
   - Expected tables and indexes match that version's schema.
   - `PRAGMA integrity_check` returns `ok`.
   - **Explicit `CHECK` and invariant queries** run manually (defense in depth: covers non-trusted/UDF `CHECK` expressions skipped under `trusted_schema=OFF` as well as cross-table and application invariants such as `last_item_id`, disjoint IDs, `item_fts` parity, calendar dates, Unicode rules, and `vault` bounds).
   - `PRAGMA foreign_key_check` returns zero rows.
   - `maintenance_state.last_item_id` is `>=` every `items.id` and `secrets.id`, with disjoint IDs across both tables.
   - `item_fts` row IDs match `items.id` (ordinary live and trashed rows).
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
4. Reload preferences, `maintenance_state(id, last_item_id, last_reminder_date, last_auto_backup_at)`, and `plain_meta` before publishing the first workspace view.
5. Advance marker to `phase = "verified"`.

### Phase 5: Retire recovery state

Delete `recovery_db_path`, `quarantine_dir`, and any leftover staging file. `fsync` the directory on POSIX. Remove the replacement marker last. Inform the user that older independent backups can still retain previously deleted records.

## Crash recovery matrix

Every reopen runs this resolution **under the OS instance lock** before normal open and must be **idempotent** across repeated crashes/reopens:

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

Ordinary notes and snippets **only**, even while the vault is unlocked. Secret export (plaintext or encrypted bundles) is [deferred post-v1](../FUTURES.md). Export never reads or writes `secrets` and never exports trashed rows (`deleted_at IS NOT NULL`).

- **Scope.** One selected live note or snippet, or all live notes and snippets. Single-item export rejects secrets and trashed rows without creating output.
- **Formats.**
  - **Stash JSON v1** (deterministic round-trip interchange format; exact bounds and schema below).
  - **Markdown** (human reading; not an import format in v1).
- **Stash JSON v1 bounds (identical for export and import).**
  - Maximum serialized payload size: **`67_108_864` bytes (`64 MiB`)**, measured on the exact UTF-8 JSON bytes (no BOM).
  - Maximum item count: **`50_000` items**.
  - **No truncation.** Never omit, clip, or split items to fit either limit.
  - **When an export exceeds bounds:** Abort before publishing (leave no partial file and leave any existing destination intact), return `export_size_limit_exceeded` or `export_item_limit_exceeded`, and direct the user to create a full SQLite backup (`Backup now`) or export a smaller subset. A full export exceeding `64 MiB` or `50_000` items—or a single item exceeding `64 MiB`—cannot be written as Stash JSON v1.
- **Envelope and ordering.** Emit UTF-8 JSON (no BOM) with exact top-level keys `{ "format": "stash-export", "version": 1, "items": [ ... ] }`. Order `items` deterministically by `created_at ASC, id ASC`; order each item's `tags` by `normalized_name ASC`. Emit `items: []` when zero eligible items exist. Always emit all 9 item fields below for every exported item.
- **Stash JSON v1 item schema** (mapped to `items(id, kind, title, body, language, description, pinned, usage_count, revision, created_at, updated_at, deleted_at)` and `tags`/`item_tags`):

| Field | Presence | JSON type and constraints | Database mapping |
| --- | --- | --- | --- |
| `kind` | Required | Exact string `"note"` or `"snippet"` | `items.kind` |
| `title` | Required | String (not `null`). Export emits `items.title` verbatim (`length(trim(title)) > 0`). On import, blank/whitespace-only `title` is allowed only if `body` has non-whitespace (derive title per [titles and tags](../requirements/items.md#titles-and-tags) before insert). | `items.title` |
| `body` | Required | String (not `null`), verbatim whitespace/indentation/newlines. May be `""` when `title` is nonblank. | `items.body` |
| `language` | Required | String (not `null`). `"note"`: exact lowercase `"markdown"`. `"snippet"`: nonblank string (`trim(language) != ""`), verbatim. | `items.language` |
| `description` | Required | String (not `null`), verbatim (`""` when absent). | `items.description` |
| `tags` | Required | Array of strings (not `null`). Canonical display strings preserving stored casing; each trimmed tag is `1..=64` Unicode scalar values with no within-item canonical duplicates. | `tags` + `item_tags` |
| `pinned` | Required | JSON boolean (`true` / `false`; never `0`/`1`). | `items.pinned` (`1` / `0`) |
| `created_at` | Optional on import (always exported) | Signed 64-bit JSON integer UTC Unix ms (never `null`, float, or string). | `items.created_at` |
| `updated_at` | Optional on import (always exported) | Signed 64-bit JSON integer UTC Unix ms (never `null`, float, or string). | `items.updated_at` |

- **Excluded fields.** Never emit—and reject as `unknown_field` on import—`id`, `deleted_at`, `revision`, `usage_count`, `frequency_score`, and all secret-only fields (`rows`, `private_notes`, `search_private_notes`, `expires_at`, `search_expiry`, `payload`, `name`).
- **Atomic write and privacy.** Write to a private temp file in the destination directory, enforce the `64 MiB` and `50_000` item limits before publish, `fsync` the temp file, atomically rename into place, and `fsync` the parent directory on POSIX. On failure or cancellation, delete only the temp file and leave any existing destination file untouched. Redact paths and contents from logs and error diagnostics.

## Import contract

Support **Stash JSON v1** only (ordinary notes and snippets; secret import and Markdown import are outside v1).

1. **Complete pre-write validation (zero DB writes on any failure).**
   - **Size bound before read.** Check file byte size before loading into memory; reject files `> 67_108_864` bytes (`64 MiB`) with `import_size_limit_exceeded`.
   - **Encoding and strict schema.** Require valid UTF-8 without BOM (`invalid_utf8`). Parse strictly with `deny_unknown_fields` on both top-level and item objects (`malformed_json`, `unknown_field`, `missing_field`, `invalid_field_type`).
   - **Envelope.** Require exact `format == "stash-export"` (`unsupported_format`), exact JSON integer `version == 1` (`unsupported_version`; reject `1.0`, `"1"`, booleans, and other integers), and `items` as a JSON array with `0..=50_000` elements. Reject immediately when count exceeds `50_000` (`import_item_limit_exceeded`) before finishing full deserialization.
   - **Every item (indices `0..len`, including the final record):**
     - `kind` is exact `"note"` or `"snippet"` (`unsupported_kind`; explicitly reject `"secret"`).
     - `title`, `body`, `description` are non-null strings. Reject blank/whitespace-only `title` together with blank/whitespace-only `body` (`missing_title_or_body`). Nonblank `title` with empty `body` is valid. Blank/whitespace-only `title` with non-whitespace `body` derives a title per [titles and tags](../requirements/items.md#titles-and-tags) before insert so `CHECK (length(trim(title)) > 0)` holds.
     - `language` is a non-null string:
       - `kind == "note"`: require exact lowercase `"markdown"`. Reject mismatches (`""`, `"Markdown"`, `"md"`, `"plain"`, `" markdown "`, or any other string) with `invalid_note_language`. Do not normalize.
       - `kind == "snippet"`: require nonblank (`trim(language) != ""`), stored verbatim; reject blank/whitespace-only with `invalid_snippet_language`.
     - `tags` is a non-null array of strings. Trim each tag; require `1..=64` Unicode scalar values after trimming (`invalid_tag_length`); reject within-item duplicates under the single versioned canonicalization rule (`duplicate_tag`: trim, Unicode normalize, full case fold, preserving internal spaces).
     - `pinned` is a JSON boolean (`true` / `false`; reject `0`, `1`, strings, or `null` with `invalid_field_type`).
     - **Timestamps.** Sample one `t_import` UTC Unix ms instant per import. Any present timestamp must be a signed 64-bit JSON integer (reject explicit `null`, floats, strings, booleans, and `i64` overflow with `invalid_field_type`):

| `created_at` | `updated_at` | Import rule |
| --- | --- | --- |
| Present | Present | Use both verbatim if `updated_at >= created_at`; else reject with `invalid_timestamp_order`. |
| Absent | Absent | Set `created_at = t_import` and `updated_at = t_import`. |
| Present | Absent | Set `updated_at = created_at`. |
| Absent | Present | Reject with `missing_created_at`. |

2. **Single atomic write transaction.**
   - For `0` items (`items: []`), perform zero DB writes and report success.
   - Otherwise, in **one** SQLite write transaction:
     - Allocate fresh sequential local IDs from `maintenance_state.last_item_id` (reject `i64` overflow with no partial writes).
     - Resolve canonical tags against `tags.normalized_name` (reusing existing `display_name`, or the first-seen `display_name` in batch order for new tags) and insert new `tags` rows as needed.
     - Insert into `items(id, kind, title, body, language, description, pinned, usage_count, revision, created_at, updated_at, deleted_at)` with `usage_count = 0`, `revision = 1`, and `deleted_at = NULL`, plus matching `item_tags` and `item_fts` rows.
     - Roll back **every** record on any constraint, allocator overflow, or I/O failure.
3. **Post-commit refresh and safe errors.** Invalidate `plain_meta`, `cached_order`, tag/language suggestions, and active views **once** after commit. Report failures using only the safe reason code (and 0-based `item_index` when item-scoped)—never echo titles, descriptions, bodies, languages, tags, or raw paths.
   - Frozen reason codes: `export_size_limit_exceeded`, `export_item_limit_exceeded`, `import_size_limit_exceeded`, `import_item_limit_exceeded`, `invalid_utf8`, `malformed_json`, `unknown_field`, `missing_field`, `invalid_field_type`, `unsupported_format`, `unsupported_version`, `unsupported_kind`, `missing_title_or_body`, `invalid_note_language`, `invalid_snippet_language`, `invalid_tag_length`, `duplicate_tag`, `missing_created_at`, `invalid_timestamp_order`.

## Verify

1. **Stepping and contention.** Run online backup during concurrent writes, forced `Busy`/`Locked` (hitting the `64`-retry cap and resetting on `More`), cancellation mid-step, and monotonic deadline expiration (`5 ms` max retry sleep clipped to remaining deadline). Confirm committed WAL frames and wrapped `vault` credentials appear in the standalone snapshot, `journal_mode=DELETE` holds, and incomplete temp files are deleted without affecting prior snapshots.
2. **Rotation.** Exceed automatic retention (`5`), then force a scheduled backup failure. Confirm all manual backups and the last usable automatic copy survive, and `maintenance_state.last_auto_backup_at` does not advance on failure.
3. **Restore validation.** Reject foreign files, unknown/newer `user_version`, bad `CHECK` invariants (verifying manual checks run under `trusted_schema=OFF`), mismatched `item_fts` row IDs, `maintenance_state.last_item_id` below max `items.id`/`secrets.id`, overlapping `items.id`/`secrets.id`, and crafted `vault` rows exceeding KDF bounds *before* Argon2id allocation. Verify supported older backups migrate in staging only and fail cleanly without modifying the live DB.
4. **Crash recovery.** Interrupt every phase in the [crash recovery matrix](#crash-recovery-matrix) (including mid-move in Phase 3 with `-wal`/`-shm` present, Phase 4 failure after candidate copy, and ambiguous dual-mismatch). Reopen **twice** per case. Verify either the intact old collection or the complete replacement—never a mixture or mixed WAL sidecars.
5. **Post-restore state.** Back up a committed WAL change and a trashed item; delete an active item after backup; advance past the trashed item's 720h deadline. Confirm cancel and corrupt input keep live data intact. Confirm valid restore returns the active item, purges overdue Trash before display, reopens locked, clears owned clipboard, and prevents stale callbacks from acting on reused IDs after `db_generation` advances.
6. **Portability boundaries and atomicity.**
   - **Vault-unlocked export:** Export one and all ordinary items as Stash JSON v1 and Markdown while the vault is unlocked; verify zero secrets and zero trashed items appear, single-item secret/trashed export writes nothing, and deterministic ordering holds.
   - **Exact size bounds:** `67_108_864` bytes (`64 MiB`) succeeds on both export and import; `67_108_865` bytes fails atomically (`export_size_limit_exceeded` directing to full SQLite backup with destination untouched; `import_size_limit_exceeded` before full read with zero DB writes).
   - **Exact item bounds:** `0` items emits `items: []` and imports as a no-op; `50_000` items (within `64 MiB`) round-trips cleanly; `50_001` items fails atomically without truncation (`export_item_limit_exceeded` directing to full SQLite backup; `import_item_limit_exceeded` with zero DB writes).
   - **Timestamp combinations:** Test `both present` (`updated_at == created_at` passes, `updated_at > created_at` passes, `updated_at < created_at` fails `invalid_timestamp_order`), `both absent` (both set to sampled `t_import`), `created_at` only (`updated_at = created_at`), and `updated_at` only (fails `missing_created_at`). Reject explicit `null`, float `1.0`, string timestamps, and `i64` overflow (`invalid_field_type`).
   - **Language rules:** Note `"markdown"` passes; `""`, `"Markdown"`, `"md"`, `"plain"`, `" markdown "` fail (`invalid_note_language`). Snippet nonblank passes; `""` and `"   "` fail (`invalid_snippet_language`).
   - **Strict schema and encoding:** Reject UTF-8 BOM, invalid UTF-8, unknown top-level/item keys (including `id`, `deleted_at`, `revision`, `usage_count`, `frequency_score`, `rows`), missing required fields, `pinned: 1`, `version: 1.0`, `version: "1"`, `format != "stash-export"`, and `version != 1`.
   - **Titles and tags:** Blank `title` + non-whitespace `body` derives a valid title; blank `title` + whitespace-only `body` fails (`missing_title_or_body`); nonblank `title` + empty `body` passes. Tags of 1 and 64 Unicode scalar values pass; 0 (empty/whitespace-only) and 65 fail (`invalid_tag_length`); case-folded/normalized within-item duplicates fail (`duplicate_tag`).
   - **Atomicity and redaction:** Import a valid batch whose **final** record fails validation (e.g., `kind: "secret"`, malformed JSON, `invalid_note_language`, `missing_created_at`, `duplicate_tag`, or 65-code-point tag) and verify zero rows inserted and unchanged `maintenance_state.last_item_id`, `tags`, `item_tags`, and `item_fts`. Confirm error output includes only reason code and 0-based `item_index`, never imported content.
