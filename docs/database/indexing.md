# Indexing, query plans and pagination

[Database](../DATABASE.md) · [Schema](schema.md#indexes-and-checks) · [Retrieval](retrieval.md) · [Ranking](ranking.md) · [Evidence](evidence.md)

Use narrow projections, partial covering indexes, and keyset pagination for database-backed lists. Measure query plans on populated fixtures before adding secondary indexes.

## Initial indexes and rationale

Each index adds storage bytes and write amplification on inserts, updates, and deletes. Ship only the initial set defined in [Schema](schema.md#canonical-v1-bootstrap); defer `created_at`, `title`, `language`, and specialized filter indexes until populated `EXPLAIN QUERY PLAN` traces and latency measurements justify them.

| Index | Target path | Why it earns its cost |
| --- | --- | --- |
| `idx_items_rank_meta` (partial covering) | Startup load for [Home Frequency ranking](ranking.md) | Serves `id`, `kind`, `pinned`, `usage_count`, `updated_at` without touching `body` pages. Query predicate matches index predicate exactly. |
| `idx_items_live_updated` (partial covering) | Empty-query Search (`Updated` newest first) and deep browsing | Leads with `deleted_at` so SQLite serves `id`/`title` projections from the index with no table lookup or temp sort. |
| `idx_items_deleted` | Trash browsing and overdue purge | Bounds retention scans to trashed ordinary rows. |
| `idx_secrets_deleted` | Locked retention cleanup | Purges overdue secrets by `deleted_at` without decrypting payloads or scanning live secrets. |
| `tags(normalized_name)` (unique) | Tag lookup and deduplication | Enforces canonical Unicode key uniqueness computed in Rust. |
| `idx_item_tags_tag_item` | Multi-tag AND filtering | Reverses PK `(item_id, tag_id)` to intersect tag sets. |
| `item_fts` (FTS5 virtual table) | Ordinary text and identifier search | Indexed prefix search over `heading` and `detail`; see [Search](retrieval.md#search). |

<a id="measured-query-plans-from-stash-sqlite-lab"></a>

## Query plan goals

All benchmark measurements, CI cell counts, byte deltas, and latency ratios live in [Evidence](evidence.md#hypothesis-decisions). Production SQL templates use the canonical names from [Schema](schema.md#canonical-v1-bootstrap).

Home metadata load (goal: covering index search on `idx_items_rank_meta`, zero table lookup). **Must repeat `AND kind != 'secret'` verbatim** to match the partial index predicate — omitting it causes SQLite to skip `idx_items_rank_meta` even though `CHECK (kind IN ('note', 'snippet'))` already excludes `'secret'`:

```sql
SELECT id, kind, pinned, usage_count, updated_at
FROM items
WHERE deleted_at IS NULL AND kind != 'secret';
```

Updated list, first page (goal: covering index search on `idx_items_live_updated`, no `USE TEMP B-TREE FOR ORDER BY`):

```sql
SELECT id, title
FROM items
WHERE deleted_at IS NULL
ORDER BY updated_at DESC, id ASC
LIMIT 50;
```

Updated list, keyset seek after cursor `(updated_at, id)` (goal: covering index search on `idx_items_live_updated`, no temp sort):

```sql
SELECT id, title
FROM items
WHERE deleted_at IS NULL
  AND updated_at <= ?1
  AND (updated_at < ?1 OR id > ?2)
ORDER BY updated_at DESC, id ASC
LIMIT 50;
```

One-time cursor lookup at offset (goal: covering index search on `idx_items_live_updated`, no table lookup):

```sql
SELECT updated_at, id
FROM items
WHERE deleted_at IS NULL
ORDER BY updated_at DESC, id ASC
LIMIT 1 OFFSET ?1;
```

Trash paging and overdue retention purge (goal: covering index search on `idx_items_deleted` and `idx_secrets_deleted`, no live-row scan):

```sql
SELECT id
FROM items
WHERE deleted_at IS NOT NULL
ORDER BY deleted_at DESC, id ASC
LIMIT 50;

SELECT id
FROM items
WHERE deleted_at IS NOT NULL AND deleted_at <= ?1;

SELECT id
FROM secrets
WHERE deleted_at IS NOT NULL
ORDER BY deleted_at DESC, id ASC
LIMIT 50;

SELECT id
FROM secrets
WHERE deleted_at IS NOT NULL AND deleted_at <= ?1;
```

Tag intersection lookup (goal: covering index search on `idx_item_tags_tag_item`):

```sql
SELECT item_id
FROM item_tags
WHERE tag_id = ?1;
```

## Projection and paging caveats

- **Cursor acquisition cost.** Keyset seek skips prior rows only *after* acquiring `(updated_at, id)`. Deep offset jumps still pay the one-time cursor lookup; see [Evidence](evidence.md#hypothesis-decisions) for lab H1 context.
- **Timestamp list ≠ Home ranking.** Covering-index `Updated DESC, id ASC` plans do not establish [Home Frequency ranking](ranking.md) latency; benchmark Home ranking separately on production-shaped data.
- **Narrow projections.** Even with `body` co-located in `items`, fetch covering metadata/IDs first, batch-load visible card fields and bounded excerpts for the visible slice only, and fetch full `body` on demand for Detail or Editor. Keep `body` and `SELECT *` out of list queries.
- **Exact predicate parity.** Partial indexes activate only when the query's `WHERE` clause implies the index predicate (for example, `deleted_at IS NULL AND kind != 'secret'` on `idx_items_rank_meta`). Changing a predicate silently degrades to a full scan.
- **Leading column for covering status.** `idx_items_live_updated` includes leading `deleted_at` so SQLite resolves `WHERE deleted_at IS NULL` inside the index without opening `items` for a deferred seek.
- **Collation and direction parity.** Match collation identically between `ORDER BY` and keyset cursor comparisons (especially for `Title` sorts) so rows neither duplicate nor skip across page boundaries. Reversing `Updated ASC, id ASC` cannot scan a `(updated_at DESC, id ASC)` index straight backward without reordering ties.

## Pagination strategy

| Approach | Appropriate use | Contract and caveats |
| --- | --- | --- |
| Keyset pagination | `Updated`, `Created`, `Deleted`, `Permanent deletion`, and other stable DB-backed orders | Carry the last visible row's `(sort_key, id)` tuple. For `Updated DESC, id ASC`, continue with `updated_at <= ?1 AND (updated_at < ?1 OR id > ?2)`. Reverse **only** the primary key; keep `id ASC` for ties. |
| Cached ordered IDs | [Home Frequency](ranking.md) and mixed ordinary + unlocked-secret ranking | Compute in Rust at one `rank_now` UTC snapshot, store ordered IDs in `cached_order`, slice the visible page, and batch-fetch card projections restoring requested order. |
| Bounded offset | Small collections or occasional direct jumps without a cursor | Use only with a bounded limit; avoid deep unbounded offsets over wide scans. |
| Full-row preload | Avoid for bodies | Hold only compact ranking metadata (`plain_meta` / unlocked `secret_meta`) in memory. |

Discard active cursors whenever filters, sort field, sort direction, vault authorization, or committed collection membership changes. Restore the visible scroll anchor by stable ID.

## Acceptance criteria

- On a populated 10k fixture, `EXPLAIN QUERY PLAN` confirms:
  - `idx_items_rank_meta` serves the Home metadata load as a covering index with no table lookup.
  - `idx_items_live_updated` serves the `Updated DESC, id ASC` first page, keyset seek, and cursor lookup as a covering index with no `USE TEMP B-TREE FOR ORDER BY`.
  - `idx_items_deleted` and `idx_secrets_deleted` serve Trash paging and overdue purge scans.
  - `idx_item_tags_tag_item` serves tag-to-item lookup.
  - Assert index usage, covering status, and absence of unexpected temp sorts; avoid pinning SQLite's full formatted plan text across versions.
- Keyset pagination over tied `updated_at` timestamps spanning page boundaries yields zero duplicate IDs and zero skipped IDs in both forward and reversed primary-key directions.
- List queries transfer zero unrendered `body` values for off-screen cards.
- Every newly proposed secondary index ships with before/after `EXPLAIN QUERY PLAN`, DB byte delta, and write-latency delta on a populated fixture.
