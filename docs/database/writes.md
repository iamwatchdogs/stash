# Writes and drafts

[Database](../DATABASE.md) · [Items and writes](../requirements/items.md) · [Frequency accounting](../requirements/retrieval.md#frequency-ranking) · [Worker ownership](runtime.md#ownership) · [Editor preferences](../design/preferences.md#editor)

## Draft state machine and fields

Model the active editor session as an explicit single-draft state machine in memory (parallel multi-draft sessions are [deferred post-v1](../FUTURES.md)):

```mermaid
stateDiagram-v2
    state "New clean draft" as NewClean
    state "Modified (dirty)" as Dirty
    state "Validating" as Validating
    state "Dirty with field errors" as Invalid
    state "Saving" as Saving
    state "Dirty with recoverable error" as SaveFailed
    state "Dirty (keep newer changes)" as DirtyNewer
    state "Committed clean" as Committed

    NewClean --> Dirty: edit
    Dirty --> Validating: save / autosave
    Dirty --> NewClean: revert to baseline (non-Duplicate)
    Validating --> Invalid: validation error
    Validating --> Saving: valid
    Invalid --> Dirty: edit field
    Saving --> SaveFailed: write / conflict / lock error
    Saving --> DirtyNewer: newer edit during save
    Saving --> Committed: commit ok & draft_gen matches
    SaveFailed --> Saving: retry save
    SaveFailed --> Dirty: edit field
    DirtyNewer --> Validating: save / autosave (updated rev baseline)
    Committed --> Dirty: edit
```

**Exit / cancel recovery from error states:**
- From `Invalid`: block navigation/quit until the user fixes the field errors or explicitly chooses **Discard**; never save invalid data.
- From `SaveFailed`: keep the draft open and dirty, expose **Retry** and **Discard**, and block navigation/quit unless the user explicitly discards.
- From `DirtyNewer`: suspend any pending navigation/tab switch initiated by the earlier save until the newer `draft_generation` is either saved (matching baseline `rev`) or explicitly discarded.

Retain in memory for the active draft:

- Last committed values (baseline for value-based dirty checks)
- Current draft values (secret `rows` addressed by 0-based array position)
- Item ID (if saved) and saved `items.kind` (immutable after first commit)
- Last committed `revision`
- Current `draft_generation`
- Pending write generation (at most **one** pending save per draft)
- Originating `database_generation` (and `vault_session_id` for secrets)
- Validation state and originating workspace state

Use value-based dirty checks ([Drafts and commits](../requirements/items.md#drafts-and-commits)): reverting edits to initial/last-committed values returns a normal draft to clean; a **Duplicate** starts and stays dirty until saved or discarded ([duplicate exception](../requirements/items.md#duplicate-an-item)).

## Autosave policy and timing

Manual save is the default; optional debounced autosave defaults to 1 s with choices 0.5, 1, 2 and 5 s ([Editor preferences](../design/preferences.md#editor)).

| Item state | Automatic persistence |
| --- | --- |
| New note or snippet | Explicit first save only |
| Existing note or snippet | Optional debounced autosave per [Editor preferences](../design/preferences.md#editor) |
| Duplicate (any type) | Explicit first save only |
| Secret (new or existing) | Explicit save only (never persist partial secret drafts) |

## Commit one revision

1. **Validate and capture identity.** Validate fields and derive missing titles per [Titles and tags](../requirements/items.md#titles-and-tags). Compute `tags.normalized_name` in Rust (Unicode trim, normalize, full case fold, preserving internal spaces). Compare stored fields by value to detect no-ops. Capture `draft_generation`, `database_generation`, item ID and expected `revision`. Enforce one pending save per draft.
2. **Check write eligibility in a short transaction.** Allocate a new ID from `maintenance_state.last_item_id` (creates/duplicates; reject `i64` overflow), or match expected `id`, live state (`deleted_at IS NULL`) and `revision`. Preserve the draft and return a conflict on stale match. Reject changes to saved `items.kind`. Skip timestamp/revision advancement on no-op.
3. **Commit atomically.** Update `items`, `item_tags`, `tags` (insert missing `normalized_name` preserving first `display_name`; prune orphans) and `item_fts(rowid, heading, detail)` ([Search](retrieval.md#search)) in one SQLite transaction. Always use explicit `INSERT` or `UPDATE ... WHERE id = ? AND revision = ?` — **never `INSERT OR REPLACE`** on `items` or `secrets` (conflict replacement cascades `item_tags` and, if `recursive_triggers` is off, bypasses immutability triggers). Reject `i64::MAX` overflow on `usage_count` or `revision` updates. For secrets, use only the [authorized encrypted write path](vault.md#lock-races). Roll back every part on failure. Publish success only after commit returns.
4. **Update derived state after commit.** Mirror committed metadata into `plain_meta` (or unlocked `secret_meta`), mark ranking `dirty`, invalidate affected `cached_order`/keyset pages/tag caches, and reapply the originating query and selection by ID. If the mirror update fails, discard and reload from SQLite.
5. **Reconcile draft generation.** Keep edits arriving after the in-flight save started dirty against the newly committed baseline. Resume a pending navigation or tab switch only when active `draft_generation` matches the committed generation.

### Event-by-event mutation matrix

| Event | `created_at` | `updated_at` | `usage_count` | `revision` | `deleted_at` / FTS / cache |
| --- | --- | --- | --- | --- | --- |
| Create or save duplicate | Set (new UTC ms) | Set (`= created_at`) | `0` | `1` | `NULL`; insert `item_fts` (ordinary); mark ranking `dirty` |
| Edit content, description, language, tags or pin | Preserve | Advance (`>= prev + 1 ms`) | Preserve (never overwrite from draft) | Advance (`+1`) | Keep `NULL`; reindex `item_fts` if searchable field changed; prune orphan `tags`; mark ranking `dirty` |
| No-op save or cancelled draft | Preserve | Preserve | Preserve | Preserve | No SQLite, FTS or ranking writes |
| Successful counted copy or full-page open (outside Trash) | Preserve | Preserve | Atomic `usage_count + 1` | Preserve | No `item_fts` write; mirror count; mark ranking `dirty` |
| Preview, selection, render, search or failed copy | Preserve | Preserve | Preserve | Preserve | No writes |
| Move to Trash | Preserve | Preserve | Preserve | Advance (`+1`) | Set `deleted_at` (UTC ms); keep `item_fts` row for Trash search; invalidate orders |
| Restore / Undo | Preserve | Preserve | Preserve | Advance (`+1`) | Clear `deleted_at`; retain `item_fts` row; no recency bonus; invalidate orders |
| Permanent purge | Removed | Removed | Removed | Removed | Delete `items` / `secrets`, cascade `item_tags`, prune orphan `tags`, delete `item_fts`; never lower `maintenance_state.last_item_id` |

### Usage races and revision separation

`revision` tracks write concurrency; `updated_at` tracks user-visible history. Two writes in the same millisecond still produce distinct revisions, and background usage increments never cause false edit conflicts.

- **Ordinary records.** Execute `UPDATE items SET usage_count = usage_count + 1 WHERE id = ? AND deleted_at IS NULL` without advancing `revision` or `updated_at`. Content saves omit `usage_count` so a stale draft never clobbers a concurrent increment.
- **Encrypted secret records.** `usage_count` and `revision` both live inside the authenticated payload. Serialize read-modify-encrypt on the vault/worker path against the latest committed payload, preserve the live `usage_count`, reseal with a fresh 24-byte nonce, and recheck `vault_session_id` and `deleted_at IS NULL` inside the commit boundary.
- **Decouple clipboard from persistence.** A failed `usage_count` write never rolls back or replays a completed clipboard copy. Report persistence failure safely without retrying the copy.

### Concrete save interleaving traces

**1. Earlier autosave completing after a newer edit (draft generation guard):**

```mermaid
sequenceDiagram
    participant User
    participant Draft as Editor draft
    participant Save as Autosave

    Note over Draft,Save: Revision 8 committed (clean baseline = rev 8)
    User->>Draft: Edit (draft_gen 9, dirty)
    Draft->>Save: Start autosave (snapshot = draft_gen 9, expected_rev = 8)
    User->>Draft: Edit (draft_gen 10, dirty, newer content)
    Save-->>Draft: Complete (commits rev 9, returns draft_gen 9, committed_rev = 9)
    Note over Draft: Reconcile: active draft_gen (10) != saved draft_gen (9)
    Note over Draft: Update committed baseline to rev 9 / expected_rev = 9
    Note over Draft: Keep draft_gen 10 OPEN and DIRTY
    Note over Draft: Suspend any pending navigation/tab switch until draft_gen 10 resolves
```

**2. Counted copy interleaved with a content edit:**

```mermaid
sequenceDiagram
    participant User
    participant Draft as Editor draft
    participant DB as SQLite

    Note over DB: Committed: rev 8, usage_count 5, body "A"
    User->>Draft: Open editor draft (body "A" to "B", expected_rev 8)
    User->>DB: Copy item from card (atomic usage_count = 6)
    Note over DB: rev stays 8, updated_at unchanged
    Draft->>DB: Save body "B" WHERE id = ? AND revision = 8 (omits usage_count column)
    Note over DB: Result: rev 9, body "B", usage_count 6 — both survive
```

**3. Lock during a pending secret write:**

- Serialize commit authorization with vault revocation per [Lock races](vault.md#lock-races).
- If lock wins before commit, roll back the uncommitted transaction and discard sensitive state.
- If commit wins before lock, keep the durable change in `secrets`, suppress late sensitive responses and keep the vault locked.

## Verify

- **Stale autosave race.** Delay save A (`draft_gen 9`), edit B (`draft_gen 10`), complete A and attempt to leave: B stays open and dirty with baseline `rev 9`.
- **Usage interleaving.** Interleave a counted copy with a content edit on an ordinary item and an unlocked secret; both edit and incremented `usage_count` survive. A failed usage write leaves the clipboard copy intact without replay.
- **No-op and clock rollback.** Saving unchanged content performs zero writes and leaves `updated_at`/`revision` unchanged. Backward system clock on a real edit enforces `updated_at >= prev + 1 ms`.
- **Transaction atomicity.** Inject failure after updating `item_tags` and before updating `item_fts`, then reopen: old body, tag links, `item_fts`, `revision` and timestamps agree completely.
- **Secret write vs lock.** Exercise commit-first and lock-first orderings: no uncommitted write persists after lock and no late response publishes while locked.
- Run [editing acceptance](../requirements/acceptance/editing.md) covering invalid input, duplication, autosave defaults and failed exit.
