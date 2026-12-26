# Indexing, query plans and pagination

[Database](../DATABASE.md) · [Schema](schema.md#indexes-and-checks) · [Retrieval](retrieval.md) · [Ranking](ranking.md) · [Evidence](evidence.md)

Use narrow projections, partial covering indexes and cursor-based pagination for database-backed lists. Measure query plans on populated fixtures before adding secondary indexes.

## Initial indexes and rationale

Every additional index adds disk bytes and write amplification on inserts, updates and deletes. Ship only the initial set below (defined in [Schema](schema.md#indexes-and-checks)); defer `created_at`, `title`, `language` and specialized filter indexes until real `EXPLAIN QUERY PLAN` traces and latency measurements justify them.

| Index | Target path | Why it earns its cost |
| --- | --- | --- |
| `idx_items_rank_meta` (partial covering) | Startup load for [Home Frequency ranking](ranking.md) | Supplies `id`, `kind`, `pinned`, `usage_count`, `updated_at` without touching wide `body` pages. Predicate must match the load query so SQLite selects the partial index. |
| Live `items(updated_at DESC, id ASC, title)` (partial covering) | Empty-query Search (`Updated` newest first) and deep list browsing | Eliminates `USE TEMP B-TREE FOR ORDER BY` and satisfies ID/title projection from the index alone. |
| `items(deleted_at DESC, id ASC) WHERE deleted_at IS NOT NULL` | Trash browsing and overdue purge | Bounds retention scans to trashed rows instead of scanning live items. |
| `secrets(deleted_at DESC, id ASC) WHERE deleted_at IS NOT NULL` | Locked retention cleanup | Lets overdue secret purge operate without decrypting payloads or scanning live secrets. |
| `tags(normalized_name)` (unique) | Tag lookup and deduplication | Enforces canonical Unicode key uniqueness created in Rust. |
| `item_tags(tag_id, item_id)` | Multi-tag AND filtering | Reverses the composite PK `(item_id, tag_id)` to intersect tag sets efficiently. |
| `item_fts` (FTS5 virtual table) | Ordinary text and identifier search | Indexed prefix search over `heading` and `detail`; see [Search](retrieval.md#search). |

## Measured query plans from `stash-sqlite-lab`

The [`stash-sqlite-lab`](https://github.com/iamwatchdogs/stash-sqlite-lab/blob/692488b/README.md) benchmark (`cc50470`, 10 measured CI cells, 10,000 synthetic rows, `PAGE = 50`, SQLite `3.55.0`) tested timestamp-ordered listing with this experimental partial covering index (`src/variants.rs`):

```sql
CREATE INDEX IF NOT EXISTS items_live_covering
  ON items(updated DESC, id ASC, title)
  WHERE deleted IS NULL;
```

The lab compared three SQL templates (`src/lib.rs` and `src/variants.rs`):

- **Baseline (`LIST`):**
  ```sql
  SELECT id, title FROM items WHERE deleted IS NULL ORDER BY updated DESC, id LIMIT 50 OFFSET ?1;
  ```
- **Seek first page (`LIST_SEEK_FIRST`):**
  ```sql
  SELECT id, title FROM items WHERE deleted IS NULL ORDER BY updated DESC, id LIMIT 50;
  ```
- **Seek after cursor (`LIST_SEEK_AFTER`):**
  ```sql
  SELECT id, title FROM items
  WHERE deleted IS NULL AND updated <= ?1 AND (updated < ?1 OR id > ?2)
  ORDER BY updated DESC, id LIMIT 50;
  ```
- **One-time cursor lookup (`CURSOR_AT_OFFSET`):**
  ```sql
  SELECT updated, id FROM items WHERE deleted IS NULL ORDER BY updated DESC, id LIMIT 1 OFFSET ?1;
  ```

Observed `EXPLAIN QUERY PLAN` output and measured cost (identical plan structure on all 10 CI cells):

| Variant | Observed plan (lab) | List p95 ratio vs baseline (median, range) | Storage overhead (`main.db`) |
| --- | --- | --- | --- |
| `baseline` | `SCAN items` + `USE TEMP B-TREE FOR ORDER BY` | `1.00×` (`1.60–5.94 ms` at 10k; up to `160.18 ms` on `macos-intel-default` at 50k) | `0 B` |
| `covering` | `SCAN items USING COVERING INDEX items_live_covering` | `0.03×` (`0.01–0.04×`) | `+249,856 B` (`+2.4%` at 10k) |
| `seek` | `SEARCH items USING COVERING INDEX items_live_covering (updated<?)` | `0.01×` (`0.00–0.01×`) | `+249,856 B` (`+2.4%` at 10k) |

*(Note: in production, column names are `updated_at` and `deleted_at` per [Schema](schema.md#ordinary-records); the SQL above quotes the lab verbatim.)*

## Projection and paging caveats

- **Cursor acquisition is not free.** The `seek` benchmark measured `LIST_SEEK_AFTER` *after* acquiring the offset-5000 cursor. That one-time `CURSOR_AT_OFFSET` lookup cost median `144.0 µs` (`98.0–265.7 µs`) across the 10 CI cells (`72.88 µs` on the local Apple M2 run). Arbitrary deep jumps still pay cursor acquisition or need another navigation anchor.
- **Timestamp list ≠ Home ranking.** The lab's fastest `seek` result measures `Updated DESC, id ASC`, not Stash's dynamic [Home Frequency ranking](ranking.md). Do not cite `0.01×` as Home's measured latency until production-shaped Frequency benchmarks run.
- **Keep projections narrow.** Even with `body` co-located in `items`, a list query must never `SELECT body` or `SELECT *` for off-screen rows. Fetch covering metadata/IDs first, then batch-load visible card fields and bounded excerpts only for the visible slice. Fetch full `body` on demand when opening Detail or Editor.
- **Check exact predicate parity.** Partial indexes only activate when the query's `WHERE` clause implies the index predicate (e.g., `deleted_at IS NULL` and `kind != 'secret'` on `idx_items_rank_meta`). Changing a predicate silently falls back to a full scan.
- **Collation parity.** `ORDER BY` and keyset cursor comparisons must use identical collation (especially for `Title` sorts) so rows are neither duplicated nor skipped across page boundaries.

## Pagination strategy

| Approach | Appropriate use | Contract and caveats |
| --- | --- | --- |
| Keyset pagination | `Updated`, `Created`, `Deleted`, `Permanent deletion` and other stable DB-backed orders | Carry the last visible row's `(sort_key, id)` tuple. For `Updated DESC, id ASC`, continue with `updated_at <= ?1 AND (updated_at < ?1 OR id > ?2)`. When reversing sort direction, reverse **only** the primary key; keep `id ASC` for tie-breaks. |
| Cached ordered IDs | [Home Frequency](ranking.md) and mixed ordinary + unlocked-secret ranking | Compute in Rust against one `rank_now` UTC snapshot, store ordered IDs in `cached_order`, slice the visible page, and batch-fetch card projections while restoring the requested order. |
| Bounded offset | Small collections or occasional direct jumps where no cursor exists | Acceptable only with a bounded limit; avoid deep unbounded offsets on wide scans. |
| Loading all rows | Avoid for full item bodies | Only compact ranking metadata (`plain_meta` / unlocked `secret_meta`) is held in memory. |

Discard active cursors whenever filters, sort column, sort direction, vault authorization or committed collection membership changes. Restore the visible scroll anchor by stable ID rather than row index.

## Acceptance criteria

- On a populated 10k fixture, `EXPLAIN QUERY PLAN` confirms:
  - `idx_items_rank_meta` is used with no table lookup for the Home metadata load query.
  - The live updated covering index is used without `USE TEMP B-TREE FOR ORDER BY` for `Updated DESC, id ASC` first page and keyset seek.
  - Deletion partial indexes are used for Trash paging and overdue purge scans.
  - Assert index usage and absence of unexpected temp sorts; avoid asserting SQLite's full formatted plan string verbatim across SQLite versions.
- Keyset pagination over tied `updated_at` timestamps spanning page boundaries produces zero duplicate IDs and zero skipped IDs in both forward and reversed primary-key directions.
- `LIST` queries and `OPEN_BODY` never transfer unrendered bodies for off-screen cards.
- Any newly proposed secondary index ships with before/after `EXPLAIN QUERY PLAN`, DB byte delta and write-latency delta on a populated fixture.
