# Schema

[Database](../DATABASE.md) · [Item fields](../requirements/items.md#stored-fields) · [Vault boundary](../requirements/vault.md#storage-boundary) · [Indexing](indexing.md) · [Ranking](ranking.md)

Every relational table uses SQLite `STRICT` typing; `item_fts` is an FTS5 virtual table. The [canonical v1 bootstrap](#canonical-v1-bootstrap) below is the single source of truth for table definitions, constraints, triggers, indexes, and header pragmas. Define later changes in [ordered migrations](runtime.md#open-and-migrate).

## Logical model vs physical storage

Stash presents three logical item types (`Note`, `Snippet`, `Secret`) through one unified in-memory item model so selection, sorting, filtering, search results, and Trash stay consistent. Physically, ordinary records and secrets live in separate tables inside one local SQLite database:

- **Notes and snippets** share `items` for relational querying, plaintext tags, FTS5 indexing, and lifecycle rules.
- **Secrets** live in `secrets` with authenticated encrypted payloads so plaintext secret metadata stays out of ordinary columns, indexes, temp tables, and FTS5.
- **Single database.** One file avoids cross-file coordination, backup skew, and crash-recovery skew between item types.

Relationships only — see [Canonical v1 bootstrap](#canonical-v1-bootstrap) for columns, types, constraints, and triggers. `maintenance_state` is a standalone singleton allocator and bookkeeping table with no foreign-key edges to `items` or `secrets`.

```mermaid
erDiagram
    tags ||--o{ item_tags : "labels"
    items ||--o{ item_tags : "tagged via"
    items ||..|| item_fts : "1:1 derived, includes Trash"
    vault ||..o{ secrets : "required before insert"
    maintenance_state
    settings
```

## Canonical v1 bootstrap

Execute once on a confirmed-empty database with `foreign_keys = ON` and `trusted_schema = OFF` ([runtime](runtime.md#connection-policy)). All tables, guards, indexes, singleton initialization, `application_id` (`0x53545348` / `"STSH"`), and `user_version` (`1`) commit atomically.

```sql
PRAGMA foreign_keys = ON;
PRAGMA recursive_triggers = ON;
PRAGMA trusted_schema = OFF;

BEGIN IMMEDIATE;

CREATE TABLE maintenance_state (
    id                  INTEGER PRIMARY KEY CHECK (id = 1),
    last_item_id        INTEGER NOT NULL DEFAULT 0 CHECK (last_item_id >= 0),
    last_reminder_date  TEXT    CHECK (
        last_reminder_date IS NULL
        OR last_reminder_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
    ),
    last_auto_backup_at INTEGER
) STRICT;

INSERT INTO maintenance_state (id, last_item_id, last_reminder_date, last_auto_backup_at)
VALUES (1, 0, NULL, NULL);

CREATE TABLE settings (
    key   TEXT PRIMARY KEY CHECK (length(trim(key)) > 0),
    value ANY  NOT NULL CHECK (typeof(value) IN ('integer', 'real', 'text'))
) STRICT;

CREATE TABLE items (
    id          INTEGER PRIMARY KEY CHECK (id >= 1),
    kind        TEXT    NOT NULL CHECK (kind IN ('note', 'snippet')),
    title       TEXT    NOT NULL CHECK (length(trim(title)) > 0),
    description TEXT    NOT NULL DEFAULT '',
    body        TEXT    NOT NULL DEFAULT '',
    language    TEXT    NOT NULL CHECK (
        (kind = 'note' AND language = 'markdown')
        OR (kind = 'snippet' AND length(trim(language)) > 0)
    ),
    pinned      INTEGER NOT NULL DEFAULT 0 CHECK (pinned IN (0, 1)),
    usage_count INTEGER NOT NULL DEFAULT 0 CHECK (usage_count >= 0),
    revision    INTEGER NOT NULL DEFAULT 1 CHECK (revision >= 1),
    created_at  INTEGER NOT NULL,
    updated_at  INTEGER NOT NULL CHECK (updated_at >= created_at),
    deleted_at  INTEGER
) STRICT;

CREATE TABLE tags (
    id              INTEGER PRIMARY KEY CHECK (id >= 1),
    display_name    TEXT    NOT NULL CHECK (length(trim(display_name)) > 0),
    normalized_name TEXT    NOT NULL UNIQUE CHECK (length(trim(normalized_name)) > 0)
) STRICT;

CREATE TABLE item_tags (
    item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
    tag_id  INTEGER NOT NULL REFERENCES tags(id)  ON DELETE CASCADE,
    PRIMARY KEY (item_id, tag_id)
) STRICT;

CREATE VIRTUAL TABLE item_fts USING fts5(
    heading,
    detail,
    tokenize = 'ascii'
);

CREATE TABLE vault (
    singleton        INTEGER PRIMARY KEY CHECK (singleton = 1),
    envelope_version INTEGER NOT NULL CHECK (envelope_version = 1),
    kdf_alg          TEXT    NOT NULL CHECK (kdf_alg = 'argon2id_v13'),
    kdf_memory_kib   INTEGER NOT NULL CHECK (kdf_memory_kib BETWEEN 8192 AND 262144),
    kdf_iterations   INTEGER NOT NULL CHECK (kdf_iterations BETWEEN 1 AND 16),
    kdf_lanes        INTEGER NOT NULL CHECK (kdf_lanes BETWEEN 1 AND 8),
    salt             BLOB    NOT NULL CHECK (length(salt) = 16),
    wrap_alg         TEXT    NOT NULL CHECK (wrap_alg = 'xchacha20poly1305'),
    wrapped_key      BLOB    NOT NULL CHECK (length(wrapped_key) = 72)
) STRICT;

CREATE TABLE secrets (
    id         INTEGER PRIMARY KEY CHECK (id >= 1),
    created_at INTEGER NOT NULL,
    deleted_at INTEGER,
    payload    BLOB    NOT NULL CHECK (length(payload) >= 41 AND substr(payload, 1, 1) = X'01')
) STRICT;

-- Guards: vault/secrets lifecycle; disjoint and alias-safe immutable IDs; immutable items.kind.
CREATE TRIGGER trg_secrets_require_vault
BEFORE INSERT ON secrets
WHEN NOT EXISTS (SELECT 1 FROM vault WHERE singleton = 1)
BEGIN
    SELECT RAISE(ABORT, 'vault must be configured before inserting secrets');
END;

CREATE TRIGGER trg_vault_no_delete_with_secrets
BEFORE DELETE ON vault
WHEN EXISTS (SELECT 1 FROM secrets)
BEGIN
    SELECT RAISE(ABORT, 'cannot delete vault while secrets exist');
END;

CREATE TRIGGER trg_items_disjoint_id_insert
AFTER INSERT ON items
WHEN EXISTS (SELECT 1 FROM secrets WHERE id = NEW.id)
BEGIN
    SELECT RAISE(ABORT, 'items.id collides with secrets.id');
END;

CREATE TRIGGER trg_secrets_disjoint_id_insert
AFTER INSERT ON secrets
WHEN EXISTS (SELECT 1 FROM items WHERE id = NEW.id)
BEGIN
    SELECT RAISE(ABORT, 'secrets.id collides with items.id');
END;

CREATE TRIGGER trg_items_id_immutable
BEFORE UPDATE ON items
WHEN NEW.id != OLD.id
BEGIN
    SELECT RAISE(ABORT, 'items.id is immutable');
END;

CREATE TRIGGER trg_secrets_id_immutable
BEFORE UPDATE ON secrets
WHEN NEW.id != OLD.id
BEGIN
    SELECT RAISE(ABORT, 'secrets.id is immutable');
END;

CREATE TRIGGER trg_items_kind_immutable
BEFORE UPDATE OF kind ON items
WHEN NEW.kind != OLD.kind
BEGIN
    SELECT RAISE(ABORT, 'items.kind is immutable');
END;

-- Initial indexes
CREATE INDEX idx_items_rank_meta
    ON items(deleted_at, kind, pinned, usage_count, updated_at, id)
    WHERE deleted_at IS NULL AND kind != 'secret';

CREATE INDEX idx_items_live_updated
    ON items(deleted_at, updated_at DESC, id ASC, title)
    WHERE deleted_at IS NULL;

CREATE INDEX idx_items_deleted
    ON items(deleted_at DESC, id ASC)
    WHERE deleted_at IS NOT NULL;

CREATE INDEX idx_secrets_deleted
    ON secrets(deleted_at DESC, id ASC)
    WHERE deleted_at IS NOT NULL;

CREATE INDEX idx_item_tags_tag_item
    ON item_tags(tag_id, item_id);

PRAGMA application_id = 0x53545348;
PRAGMA user_version = 1;

COMMIT;
```

`AFTER INSERT` on the disjoint-ID triggers catches collisions even if a caller accidentally omits `id` and lets SQLite auto-assign a rowid. Production writes always bind an explicit `id` allocated from `maintenance_state.last_item_id`.

`trg_items_id_immutable` and `trg_secrets_id_immutable` omit `OF id` intentionally: in SQLite, an `UPDATE OF id` trigger does not fire when a statement targets the rowid aliases `rowid`, `oid`, or `_rowid_`. Using `BEFORE UPDATE ON` with `WHEN NEW.id != OLD.id` catches updates through `id` and every rowid alias while allowing no-op assignments and updates to other columns.

`trg_vault_no_delete_with_secrets` prevents deleting the `vault` row while any row exists in `secrets` (it also blocks `INSERT OR REPLACE INTO vault` when `PRAGMA recursive_triggers = ON`, whereas SQLite skips `BEFORE DELETE` triggers on conflict replacement when `recursive_triggers = OFF`). Change PIN must rewrap via `UPDATE vault SET ... WHERE singleton = 1` only — never `INSERT OR REPLACE`.

## Identity and time

### Stable IDs

Allocate positive signed 64-bit integer IDs for both `items` and `secrets` from `maintenance_state.last_item_id` inside the write transaction.

- **Single shared namespace.** One collision-free ID space prevents selection, Undo tokens, async responses, merged result lists, and restores from conflating ordinary and secret IDs.
- **Allocator update.** Inside the write transaction (including imports and duplicates), read `last_item_id` from the singleton row (`id = 1`), compute `next_id = last_item_id.checked_add(1)` in Rust, persist `UPDATE maintenance_state SET last_item_id = ? WHERE id = 1`, and insert the new `items` or `secrets` row with `id = next_id`. Leave `last_item_id` unchanged on purge so committed IDs are never recycled, and never decrement it.
- **Reject rollover.** If `last_item_id == i64::MAX`, reject the allocation immediately with an overflow error — never wrap to negative values or roll over to `1`. SQLite `STRICT` typing also rejects `REAL` promotion if an integer addition overflows signed 64-bit range in SQL.
- **Validation.** During migration and snapshot validation, verify `items.id` and `secrets.id` are disjoint and `last_item_id >= MAX(id)` across both tables.
- **Cross-database isolation.** IDs persist across edits, Trash, and restore. Duplication assigns a fresh ID; import assigns fresh local IDs unless an explicit snapshot-restore contract applies. A [database generation](runtime.md#ownership) distinguishes identities across replacement.

### UTC clock and ordering

Persist timestamps as signed 64-bit integer UTC Unix milliseconds.

- Sample one UTC instant per operation so timestamps written in one transaction agree.
- **Immutable creation timestamp.** Set `items.created_at` and `secrets.created_at` once on insert and never modify them on edits, Trash, or restore (enforced in Rust/application code; no SQLite trigger guards `created_at`). For secrets, decrypted payload `created_at` must always match `secrets.created_at` ([vault payload](vault.md#payload)).
- **Monotonic `updated_at` and rollover rejection.** On a committed edit, advance `updated_at` to at least `previous updated_at.checked_add(1)` ms, even if the wall clock moves backward. Reject signed 64-bit overflow at `i64::MAX` rather than wrapping or rolling over.
- Use monotonic elapsed time (`Instant`) for delays, debounces, inactivity timeouts, and reveal timers.
- Store `maintenance_state.last_reminder_date` as a local calendar date (`YYYY-MM-DD`), distinct from UTC instants. SQLite checks only the digit-and-hyphen shape (`GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'`); Rust must validate that it is a real calendar date (month, day, leap year).
- **Timestamps vs revisions.** Timestamps record user-visible history; `revision` guards write concurrency so two writes inside one millisecond stay distinguishable ([writes and drafts](writes.md#commit-one-revision)).

## Enforcement boundary: SQLite vs Rust

SQLite guards structural integrity inside the database file under `foreign_keys = ON` and `trusted_schema = OFF`. Rust guards semantic rules, Unicode handling, allocation policy, and cross-table invariants that SQLite cannot express cleanly without unsafe extensions or procedural triggers.

| Concern | SQLite-enforced (DDL) | Rust / application-enforced |
| --- | --- | --- |
| Column types and nulls | `STRICT` typing, `NOT NULL`, `ANY` type `CHECK` on `settings.value` | Domain ranges beyond `CHECK` (e.g., known preference schemas) |
| Row identity | `id >= 1`, `PRIMARY KEY`, disjoint insert triggers, alias-safe immutable-ID triggers (`BEFORE UPDATE ON`) | Shared `maintenance_state.last_item_id` allocation via `UPDATE`, non-decreasing monotonicity, `i64::MAX` overflow/rollover rejection, migration/restore `last_item_id >= MAX(id)` check |
| Timestamps | `updated_at >= created_at` on `items` | Immutable `items.created_at` and `secrets.created_at` after insert; matching `secrets.created_at` with decrypted payload; monotonic `updated_at` with `i64::MAX` rollover rejection |
| `last_reminder_date` | Shape only: `GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'` or `NULL` | Valid local calendar date (month `01..=12`, valid day for month/leap year) |
| Text and tags | ASCII-only `length(trim(...)) > 0`, `UNIQUE (normalized_name)`, `ON DELETE CASCADE` on `item_tags` | Full Unicode trimming; [title/tag validation](../requirements/items.md#titles-and-tags); `normalized_name` canonicalization (**NFC → full Unicode default case folding → NFC**); orphan `tags` deletion; Trash-only suggestion exclusion |
| `item_fts` | FTS5 virtual table structure (`heading`, `detail`, `tokenize = 'ascii'`) | 1:1 rowid membership with `items` (including Trash) and pretokenized text updates in the same write transaction |
| `vault` and `secrets` | Singleton `vault`, parameter bounds and blob lengths, `trg_secrets_require_vault`, `trg_vault_no_delete_with_secrets`, `payload` version byte and minimum length | Pre-allocation validation before Argon2id memory allocation; `UPDATE`-only Change PIN rewrap (no `INSERT OR REPLACE`); AEAD auth/decryption; in-memory zeroization and lock wipe |
| `settings` | Non-blank ASCII-trimmed key, value type in `('integer', 'real', 'text')` | Allowlist of known [persisted preferences](../design/preferences.md) and per-key value validation |
| Concurrency | `revision >= 1` on `items`, immutable `items.kind` | Optimistic concurrency check on `revision` ([writes and drafts](writes.md#commit-one-revision)) |

## Ordinary records

Table definitions live in [Canonical v1 bootstrap](#canonical-v1-bootstrap). Key application rules for ordinary records:

- `items.title`, `items.language` (snippet), `tags.display_name`, `tags.normalized_name`, and `settings.key`: SQLite's `trim()` trims ASCII spaces only (so `\t`, `\n`, and `\u00a0` pass `length(trim(...)) > 0`); Rust enforces full Unicode trimming and [title/tag validation](../requirements/items.md#titles-and-tags) before persistence.
- **No `INSERT OR REPLACE` on `items` or `secrets`.** Always use `INSERT` or `UPDATE ... WHERE id = ? AND revision = ?`. Conflict replacement triggers implicit deletes that cascade `item_tags` and, under `recursive_triggers = OFF`, bypass `BEFORE UPDATE` immutability triggers (`kind`, `id`, `created_at`).
- **Bind native typed parameters.** SQLite `STRICT` still permits lossless affinity coercion (e.g., `'10'` or `1.0` into `INTEGER`) and `ANY` permits `Inf`. Bind native Rust types and reject non-finite floats (`NaN`, `Inf`, `-Inf`) in `settings` validation.
- `item_fts`: `rowid` matches `items.id`; `heading` and `detail` hold pretokenized text from [search indexing](retrieval.md#search). Maintain one row per ordinary item, including Trash.

### Original source and body co-location

Persist authored source verbatim (whitespace, indentation, line breaks), absent descriptions as `""`, and note language as `'markdown'`. Keep rendered Markdown, HTML previews, syntax tokens, UI card models, `frequency_score`, cached result ordering, and draft state in memory only.

Keep `body` inside `items` as the v1 default. At the target 10k–50k scale, narrow projections and partial covering indexes let SQLite read list and ranking metadata without touching body pages. Revisit a separate body table only if large-document benchmarks show page bloat or scan regressions.

## Tags: normalization, display and privacy

Production normalizes ordinary tags relationally for case-insensitive uniqueness, preserved capitalization, internal spaces, multi-tag AND intersections, prefix-ranked suggestions, Trash-only exclusion, and orphan cleanup.

- **Normalization (single versioned Rust rule).** Validate per [titles and tags](../requirements/items.md#titles-and-tags), then compute `normalized_name` in Rust: Unicode-trim surrounding whitespace, apply **NFC**, then **full Unicode default case folding**, then **NFC**, preserving internal spaces. Do **not** rely on SQLite's ASCII `COLLATE NOCASE` for Unicode equivalence.
- **Display spelling.** Persist the first accepted spelling in `tags.display_name` and reuse it when matching by `normalized_name`.
- **Rule versioning.** Changing canonicalization requires a migration that detects and resolves collisions across existing `normalized_name` values before enforcing uniqueness.
- **Lifecycle and orphans.** Retain `item_tags` rows while an item is trashed so restore preserves tags. Exclude Trash-only tags from editor suggestions. Delete an orphan `tags` row inside the write transaction when its last association disappears (edit or purge).
- **Secret tag privacy.** Keep secret tags inside the encrypted payload; merge ordinary and unlocked secret tags only in ephemeral RAM. On lock, immediately wipe secret-derived suggestions, associations, and pending lookup responses.

## Protected and application records

Table definitions live in [Canonical v1 bootstrap](#canonical-v1-bootstrap). Operational contracts:

- **`vault`.** At most one row (`singleton = 1`). Validate `envelope_version`, `kdf_alg`, `wrap_alg`, KDF bounds, and blob lengths **before** allocating Argon2id memory on unlock, Change PIN, migration, and backup restore ([vault contract](vault.md#credential-envelope)). Change PIN must rewrap in place via `UPDATE vault SET ... WHERE singleton = 1` only — **never** `INSERT OR REPLACE` (under `recursive_triggers = ON`, `trg_vault_no_delete_with_secrets` blocks its implicit delete whenever secrets exist; under SQLite's default `OFF`, conflict replacement bypasses `BEFORE DELETE` triggers). Future envelope versions widen fixed v1 lengths via migration.
- **`secrets`.** Table membership implies type `Secret`. Require a configured `vault` row before insert (`trg_secrets_require_vault`) and forbid deleting the `vault` row while any row remains in `secrets` (`trg_vault_no_delete_with_secrets`). Payload byte layout is `version (1) || nonce (24) || ciphertext || tag (16)` with version byte `0x01` and minimum length `41` ([payload format](vault.md#payload)). Keep `secrets.created_at` immutable in application code after insert and matching the decrypted payload `created_at`.
- **`settings`.** Key/value store (`key`, `value`) allowing only known [persisted preferences](../design/preferences.md) as integer, real, or text values (no `NULL` or `BLOB`). Keep drafts, queries, private filters, and navigation in memory.
- **`maintenance_state`.** Standalone singleton row (`id = 1`) initialized by bootstrap to `(1, 0, NULL, NULL)`. Tracks `last_item_id` (updated via `UPDATE maintenance_state SET last_item_id = ? WHERE id = 1`, never decremented, overflow/rollover rejected), `last_reminder_date` (shape-checked by SQLite, calendar-validated by Rust), and `last_auto_backup_at`.

Database identity and version live in SQLite header pragmas `application_id` (`0x53545348`) and `user_version` (`1`) per [open and migrate](runtime.md#open-and-migrate).

## Indexes and checks

The DDL in [Canonical v1 bootstrap](#canonical-v1-bootstrap) creates the initial indexes; see [Indexing and query plans](indexing.md) for plan goals, query templates, projection caveats, and pagination contracts.

- `idx_items_rank_meta`: exact column list and predicate from [Frequency ranking](../requirements/retrieval.md#frequency-ranking) (`WHERE deleted_at IS NULL AND kind != 'secret'`). Keep the same predicate in the load query.
- `idx_items_live_updated`: leads with `deleted_at` so SQLite reports a covering index scan/seek with no table lookup on live `WHERE deleted_at IS NULL ORDER BY updated_at DESC, id ASC` projections.
- `idx_items_deleted` / `idx_secrets_deleted`: bound Trash browsing and overdue retention purge to trashed rows (`WHERE deleted_at IS NOT NULL`).
- `idx_item_tags_tag_item`: reverses `item_tags(item_id, tag_id)` for multi-tag AND intersections.

## Acceptance criteria

### SQLite-enforced

- Every invalid structural write is rejected by SQLite under `foreign_keys = ON` and `trusted_schema = OFF`: invalid `kind`, ASCII-blank `title`, note with `language != 'markdown'`, snippet with ASCII-blank `language`, `pinned` outside `{0, 1}`, negative `usage_count`, `revision < 1`, `updated_at < created_at`, `id < 1`, `STRICT` type mismatches, duplicate `tags.normalized_name`, duplicate `item_tags` links, missing foreign keys, `maintenance_state` with `id != 1` or negative `last_item_id` or malformed `last_reminder_date` shape, `settings` with ASCII-blank key or `NULL`/`BLOB` value, `vault` with out-of-range envelope/algorithm/KDF/salt/wrapped-key values, and `secrets.payload` shorter than `41` bytes or without version byte `0x01`.
- Inserting into `secrets` with no `vault` row fails. Deleting from `vault` while any row exists in `secrets` fails (and `INSERT OR REPLACE INTO vault` also fails when `PRAGMA recursive_triggers = ON`); rewrapping via `UPDATE vault SET ... WHERE singleton = 1` succeeds without touching `secrets`. Deleting from `vault` succeeds once `secrets` is empty.
- Inserting colliding IDs across `items` and `secrets` (explicit or auto-assigned) fails. Updating `items.id` or `secrets.id` — directly or through `rowid`, `oid`, or `_rowid_` aliases — fails; updating `items.kind` fails; updating non-ID columns succeeds.
- `ON DELETE CASCADE` removes `item_tags` rows on item deletion.
- `PRAGMA application_id` equals `0x53545348` and `PRAGMA user_version` equals `1` after bootstrap; bootstrap rolls back cleanly on injected failure.

### Rust / application-enforced

- Allocating an ordinary item and a secret updates `maintenance_state.last_item_id`, purging the highest ID leaves it unchanged, reopening and inserting again assigns a strictly higher ID, and `items.id` / `secrets.id` stay disjoint. Overflow past `i64::MAX` is rejected with no wraparound or rollover.
- `items.created_at` and `secrets.created_at` remain immutable across edits, Trash, and restore; `updated_at` advances monotonically by at least `1 ms` on edits and rejects `i64::MAX` rollover.
- Valid-shape invalid calendar dates in `maintenance_state.last_reminder_date` (such as `'2026-02-30'`, which passes SQLite's `GLOB` shape check) are rejected by Rust before write and on read/migration.
- Unicode-only whitespace titles/tags/settings keys (which pass SQLite's ASCII `trim()`) are rejected by Rust.
- Tags normalized via Unicode trim + NFC + full Unicode default case folding + NFC resolve to one `tags.id` and preserve the first accepted `display_name`; orphan `tags` rows are deleted once unreferenced; Trash-only tags remain preserved for restore and excluded from editor suggestions.
- Ordinary tables, `tags`, `item_tags`, `item_fts`, and ordinary indexes contain zero secret-only tags, secret names, `usage_count`, or `updated_at`.
- `item_fts` rowid membership matches `items` (including Trash) after commit, rollback, and rebuild.
