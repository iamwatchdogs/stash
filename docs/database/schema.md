# Schema

[Database](../DATABASE.md) · [Item fields](../requirements/items.md#stored-fields) · [Vault boundary](../requirements/vault.md#storage-boundary) · [Indexing](indexing.md) · [Ranking](ranking.md)

Use SQLite `STRICT` tables for application records. FTS5 is a virtual table. Use explicit primary keys, foreign keys and checks. Require every field below unless marked optional. Define schema changes in [ordered migrations](runtime.md#open-and-migrate).

**Evidence status.** The [lab prototype](../database/evidence.md) (`cc50470`) validated `STRICT` tables, WAL storage, separate encrypted secret payloads and transactional FTS5 updates using simplified text tags and fixture IDs. The relational tag tables, shared ID allocator, millisecond UTC clock and `revision` column below are **proposed production contracts** that require verification on the real schema.

## Logical model vs physical storage

Stash presents three logical item types (`Note`, `Snippet`, `Secret`) through a unified in-memory item model so selection, sorting, filtering, search results and Trash stay consistent. Physically, ordinary records and secrets live in separate tables within one local SQLite database:

- **Notes and snippets** share `items` because they share relational querying, plaintext tags, full-text indexing and lifecycle rules.
- **Secrets** live in `secrets` with authenticated encrypted payloads so plaintext secret metadata never enters ordinary columns, indexes, temp tables or FTS5.
- **Single database rationale.** Separate databases per item type would add cross-file coordination, backup skew and crash-recovery complexity without helping the measured workload.

```mermaid
erDiagram
    tags {
        INTEGER id PK
        TEXT display_name
        TEXT normalized_name UK
    }

    item_tags {
        INTEGER item_id PK, FK
        INTEGER tag_id PK, FK
    }

    items {
        INTEGER id PK
    }

    item_fts {
        INTEGER rowid PK "matches items.id"
    }

    vault {
        INTEGER singleton PK "fixed 1"
    }

    secrets {
        INTEGER id PK
        BLOB payload "authenticated encrypted"
    }

    settings {
        TEXT key UK
    }

    maintenance_state {
        INTEGER id PK "fixed 1"
    }

    tags ||--o{ item_tags : "labels"
    items ||--o{ item_tags : "tagged via"
    items ||..|| item_fts : "1:1 derived, includes Trash"
    vault ||..o{ secrets : "logical ownership"
```

## Identity and time

### Stable IDs

Allocate positive signed 64-bit integer IDs for both ordinary and secret records from one transactional high-water mark stored in `maintenance_state`.

- **Why one shared namespace.** The lab used positive ordinary IDs and negative secret fixture IDs for synthetic generation convenience. Production uses one collision-free namespace so selection, Undo tokens, async responses, merged result lists and restored items never conflate IDs across types.
- **Allocation contract.** Advance the high-water mark inside the insert transaction, including imports and duplicates. Reject signed 64-bit overflow. Never recycle a committed ID after purge.
- **Validation.** During migration and snapshot validation, assert that `items.id` and `secrets.id` are disjoint and that the high-water mark is at least as high as every live or trashed ID across both tables.
- **Cross-database isolation.** IDs are stable across edits, Trash and restoration. Duplication always assigns a new ID. Import assigns fresh local IDs unless an explicit snapshot restoration contract applies. A [database generation](runtime.md#ownership) distinguishes identities across database replacement.

### UTC clock and ordering

Store persisted instants as signed 64-bit integer UTC Unix milliseconds (proposed production precision; the lab used integer seconds).

- Sample one UTC instant per operation so related timestamps within a transaction agree.
- For a committed edit, advance `updated_at` to at least `previous updated_at + 1 ms`, even if the wall clock moves backward.
- Use monotonic elapsed time (`Instant`) for in-process delays, debounces, inactivity timeouts and reveal timers.
- Keep local calendar dates distinct from UTC instants for reminder suppression.
- **Timestamps vs revisions.** Timestamps describe user-visible history; `revision` protects write concurrency. Two writes inside the same millisecond still produce distinct revisions. See [writes and drafts](writes.md#commit-one-revision).

## Ordinary records

| Table | Fields and constraints |
| --- | --- |
| `items` | `id` integer primary key, immutable `kind` text (`CHECK (kind IN ('note', 'snippet'))`). Non-null text `title` (`CHECK (length(trim(title)) > 0)`), `description`, `body`, `language`. Integer `pinned` (`CHECK (pinned IN (0, 1))`), `usage_count` (`CHECK (usage_count >= 0)`), `revision` (`CHECK (revision >= 1)`), `created_at`, `updated_at` (`CHECK (updated_at >= created_at)`), nullable `deleted_at`. |
| `tags` | Integer primary key `id`, non-null text `display_name`, unique non-null text `normalized_name`. Preserve the first accepted spelling. |
| `item_tags` | Composite primary key (`item_id`, `tag_id`). Integer foreign keys referencing `items(id)` and `tags(id)` with `ON DELETE CASCADE`. |
| `item_fts` | FTS5 virtual table with `rowid` equal to `items.id`, `heading` and `detail` generated by [search indexing](retrieval.md#search). One row per ordinary item including Trash. |

### Original source and body co-location

Store authored source verbatim (including whitespace, indentation and line breaks), absent descriptions as empty text (`""`), and note language as Markdown. Rust validates [titles and tags](../requirements/items.md#titles-and-tags) before persistence. Never persist derived artifacts: rendered Markdown, HTML previews, syntax-highlighting output, UI card view models, `frequency_score`, cached result ordering or draft editor state.

**Why keep `body` in `items` (proposed default, consistent with lab).** At the measured 10k–50k scale (`10.20 MB` DB at 10k rows, `52.70 MB` at 50k rows in the lab baseline), narrow projections and partial covering indexes let SQLite read list and ranking metadata without touching body pages. Splitting `body` into a separate table adds joins and extra write-transaction dependencies. Revisit a body split only if representative large-document benchmarks show page-bloat or scan regressions.

## Tags: normalization, display and privacy

The lab stored tags as simplified flat text. Production normalizes ordinary tags relationally to support case-insensitive uniqueness, preserved capitalization, spaces within tags, multi-tag AND intersections, prefix-ranked suggestions, Trash-only exclusion and orphan removal.

- **Normalization rule (single versioned Rust rule).** Apply the validation rules in [titles and tags](../requirements/items.md#titles-and-tags). Compute `normalized_name` in Rust: trim surrounding whitespace first, apply Unicode normalization and full case folding, and preserve internal spaces. Do **not** rely on SQLite's ASCII-oriented `COLLATE NOCASE` as the sole definition of Unicode tag equivalence.
- **Display spelling.** Store the first accepted spelling in `tags.display_name` and reuse it when matching by `normalized_name`.
- **Rule versioning.** Changing the canonicalization rule requires a schema migration that detects and resolves collisions across existing `normalized_name` values before enforcing uniqueness.
- **Lifecycle and orphans.** Keep `item_tags` associations while an item is trashed so restoration preserves tags. Exclude Trash-only tags from editor suggestions. Delete an orphan `tags` row inside the write transaction once its final association disappears (on edit or permanent purge).
- **Secret tag privacy.** Secret tags live strictly inside the encrypted payload; never insert a secret-only tag into `tags` or `item_tags`. While unlocked, build an ephemeral accessible tag collection in Rust merging ordinary and secret tags. On lock, immediately wipe secret-derived suggestions, associations and pending lookup responses.

## Protected and application records

| Table | Fields and constraints |
| --- | --- |
| `vault` | Zero or one row, primary key fixed to `1` (`CHECK (singleton = 1)`). Integer format version and positive KDF parameters (memory, iterations, lanes), KDF algorithm identifier, random salt blob and wrapped data key blob. |
| `secrets` | Integer primary key `id`, integer `created_at`, nullable integer `deleted_at`, authenticated `payload` blob. Table membership implies type (`Secret`). Require a configured `vault` row before insertion. See [payload format](vault.md#payload). |
| `settings` | Unique text key and typed, validated preference value. Allow only known [persisted preferences](../design/preferences.md). Keep drafts, queries, private filters and navigation in memory. |
| `maintenance_state` | Singleton row (`id = 1`) holding last allocated item ID (initialized to `0`), optional last successful reminder local date and optional last successful automatic backup instant. |

Database identity and schema version live in SQLite header pragmas (`application_id` and `user_version`) per [open and migrate](runtime.md#open-and-migrate).

## Indexes and checks

Initial indexes below cover the core ordinary, ranking, retention and tag paths. See [Indexing and query plans](indexing.md) for exact `EXPLAIN QUERY PLAN` examples from the lab, storage overhead, projection caveats and pagination contracts.

| Access path | Initial index |
| --- | --- |
| Home metadata | Use the exact `idx_items_rank_meta` columns and predicate in [Frequency ranking](../requirements/retrieval.md#frequency-ranking). Include the same predicate in the load query. |
| Updated pages | `items(updated_at DESC, id ASC, title)` restricted to live rows (`WHERE deleted_at IS NULL`). Cover the ID/title projection and fetch other fields for the page separately. |
| Trash and retention | On each of `items` and `secrets`, index `(deleted_at DESC, id ASC)` where `deleted_at IS NOT NULL`. |
| Tag intersection | Reverse association index `item_tags(tag_id, item_id)`. The primary key `(item_id, tag_id)` covers the other direction. |

## Acceptance criteria

- Invalid `kind`, blank/whitespace-only `title`, `updated_at < created_at`, negative `usage_count`, `revision < 1`, non-boolean `pinned`, duplicate `normalized_name` and duplicate `(item_id, tag_id)` links are rejected by SQLite constraints.
- Allocating an ordinary item and a secret, purging the highest ID, reopening the database and inserting again produces a strictly higher ID (never reusing the purged ID) and preserves disjoint `items.id` / `secrets.id`.
- Inserting into `secrets` without a configured `vault` row is rejected.
- Foreign-key cascades remove `item_tags` rows on permanent item deletion; orphan `tags` rows disappear once no ordinary item references them; Trash-only tags remain preserved for restore and absent from editor suggestions.
- Unicode-equivalent tags (case-folding and normalization variants with internal spaces preserved) resolve to one `tags.id` and preserve the first accepted `display_name`.
- No secret-only tag, secret name, `usage_count` or `updated_at` appears in `items`, `tags`, `item_tags`, `item_fts` or ordinary indexes.
- `item_fts` membership matches `items` (including Trash) after commit, rollback and rebuild.
- Capture and inspect `EXPLAIN QUERY PLAN` on populated fixtures before adding further indexes beyond the initial set above.
