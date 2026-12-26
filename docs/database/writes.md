# Writes and drafts

[Database](../DATABASE.md) · [Items and writes](../requirements/items.md) · [Frequency accounting](../requirements/retrieval.md#frequency-ranking) · [Worker ownership](runtime.md#ownership) · [Editor preferences](../design/preferences.md#editor)

## Draft state machine and fields

Model the active editor session as an explicit single-draft state machine in memory (parallel multi-draft creation sessions are [deferred post-v1](../FUTURES.md)):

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

    NewClean --> Dirty
    Dirty --> Validating
    Validating --> Invalid: invalid
    Validating --> Saving
    Saving --> SaveFailed: failure
    Saving --> DirtyNewer: newer edit arrived
    Saving --> Committed
```

Retain in memory for the active draft:

- Last committed values (baseline for value-based dirty checks)
- Current draft values
- Item ID (if previously saved) and saved `kind` (immutable after first commit)
- Last committed `revision`
- Current `draft_generation`
- Pending write generation (at most **one** pending save per draft)
- Originating `database_generation` (and `vault_session` for secrets)
- Validation state and originating workspace state

Apply value-based dirty detection from [Drafts and commits](../requirements/items.md#drafts-and-commits): reverting edits back to initial/last-committed values returns a normal draft to clean, while a **Duplicate** starts dirty and stays dirty until saved or discarded (see [duplicate exception](../requirements/items.md#duplicate-an-item)).

## Autosave policy and timing

Authoritative defaults and selectable intervals live in [Editor preferences](../design/preferences.md#editor) (manual save by default; optional debounced autosave with default 1 s and choices 0.5, 1, 2 and 5 s). Persistence eligibility by item state:

| Item state | Automatic persistence |
| --- | --- |
| New note or snippet | Explicit first save only |
| Existing note or snippet | Optional debounced autosave per [Editor preferences](../design/preferences.md#editor) |
| Duplicate (any type) | Explicit first save only |
| Secret (new or existing) | Explicit save only (never persist partial secret drafts) |

**Measured note (H7).** In [`stash-sqlite-lab`](evidence.md) (`cc50470`, 10 measured CI cells), coalescing 4-edit synthetic bursts reduced writes to `0.250×` (one write per burst, 9,000 writes saved across 3,000 bursts on Apple M2) with zero lost writes. Real typing pauses and interruptions will produce different savings and loss windows; treat `0.250×` as a synthetic burst measurement, not a universal production ratio.

## Commit one revision

1. **Validate and capture identity.** Validate and derive missing titles using [Titles and tags](../requirements/items.md#titles-and-tags) before creating a record. Compare stored fields by value to detect no-ops. Capture `draft_generation`, `database_generation`, item ID and expected `revision`. Enforce one pending save per draft.
2. **Check write eligibility in a short transaction.** Allocate a new ID from `maintenance_state` (for creates/duplicates) or match the expected `id`, live state (`deleted_at IS NULL`) and `revision`. For a stale match, preserve the draft and surface a conflict. Reject changes to saved `kind`. Check for a no-op before advancing timestamps.
3. **Commit atomically.** Update `items`, `item_tags`, orphan `tags` cleanup and the corresponding [`item_fts` row](retrieval.md#search) together inside one SQLite transaction. For secrets, use only the [authorized encrypted write path](vault.md#lock-races). Roll back every part on failure. Publish success only after commit returns.
4. **Update derived state after commit.** Mirror committed metadata into `plain_meta` (or unlocked `secret_meta`), mark ranking `dirty`, invalidate affected `cached_order`/keyset pages/tag caches, and reapply the originating query and selection by ID. If the in-memory mirror update fails, discard and reload it from SQLite.
5. **Reconcile draft generation.** Keep edits that arrived after the in-flight save started dirty against the newly committed baseline. Resume a pending navigation or tab switch only when the active draft generation matches the committed generation.

### Event-by-event mutation matrix

| Event | `created_at` | `updated_at` | `usage_count` | `revision` | `deleted_at` / FTS / cache |
| --- | --- | --- | --- | --- | --- |
| Create or save duplicate | Set (new UTC ms) | Set (`= created_at`) | `0` | `1` | `NULL`; insert `item_fts` (ordinary); mark ranking `dirty` |
| Edit content, description, language, tags or pin | Preserve | Advance (`>= prev + 1 ms`) | Preserve (never overwrite from draft) | Advance (`+1`) | Keep `NULL`; reindex `item_fts` if searchable field changed; prune orphan tags; mark ranking `dirty` |
| No-op save or cancelled draft | Preserve | Preserve | Preserve | Preserve | No SQLite writes, no FTS write, no ranking change |
| Successful counted copy or full-page open (outside Trash) | Preserve | Preserve | Atomic `usage_count + 1` | Preserve content revision | No `item_fts` write; mirror count; mark ranking `dirty` for next refresh |
| Preview, selection, render, search or failed copy | Preserve | Preserve | Preserve | Preserve | No writes |
| Move to Trash | Preserve | Preserve | Preserve | Advance (`+1`, ordinary) | Set `deleted_at` (UTC ms); keep `item_fts` row for Trash search; invalidate orders |
| Restore / Undo | Preserve | Preserve | Preserve | Advance (`+1`, ordinary) | Clear `deleted_at`; retain `item_fts` row; no recency bonus; invalidate orders |
| Permanent purge | Removed | Removed | Removed | Removed | Delete `items` / `secrets`, cascade `item_tags`, prune orphan `tags`, delete `item_fts` |

### Usage races and revision separation

Separating `revision` (write concurrency) from `updated_at` (user-visible history) prevents two writes within one millisecond from masquerading as the same version, and keeps background usage increments from causing false edit conflicts:

- **Ordinary records.** A counted copy or full-page open executes an atomic `UPDATE items SET usage_count = usage_count + 1 WHERE id = ? AND deleted_at IS NULL` without advancing `revision` or `updated_at`. A content save updates only content/metadata columns and **never** writes a stale draft's `usage_count` back to SQLite.
- **Encrypted secret records.** Because `usage_count` and `revision` both live inside the authenticated ciphertext payload, serialize read-modify-encrypt operations on the vault/worker path against the latest committed payload. Merge the live `usage_count` before re-encrypting and sealing with a fresh nonce. Recheck vault session and live membership (`deleted_at IS NULL`) inside the commit boundary.
- **Decouple clipboard from persistence.** A failed `usage_count` write never rolls back or replays a completed clipboard copy. Report the persistence failure safely without retrying the copy.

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
- If commit wins before lock, retain the durable change in `secrets`, suppress any late sensitive response, and keep the vault locked.

## Verify

- **Stale autosave race.** Delay save A (`draft_gen 9`), edit B (`draft_gen 10`), complete A and attempt to leave; B must remain open and dirty with updated baseline `rev 9`.
- **Usage interleaving.** Interleave a counted copy with a content edit on both an ordinary item and an unlocked secret; verify both the edit and incremented `usage_count` survive. Confirm a failed usage write leaves the clipboard copy intact and does not replay it.
- **No-op and clock rollback.** Save unchanged content and verify zero writes and unchanged `updated_at`/`revision`. Simulate a backward system clock on a real edit and verify `updated_at >= prev + 1 ms`.
- **Transaction atomicity.** Inject failure after updating `item_tags` and before updating `item_fts`, then reopen; old body, tag links, search result, `revision` and timestamps must agree completely.
- **Secret write vs lock.** Exercise both commit-first and lock-first orderings; no uncommitted write may persist after lock and no late response may publish while locked.
- Run [editing acceptance](../requirements/acceptance/editing.md) including invalid input, duplication, autosave defaults and failed exit.
