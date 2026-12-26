# Ranking

[Database](../DATABASE.md) · [Frequency ranking rules](../requirements/retrieval.md#frequency-ranking) · [Retrieval](retrieval.md) · [Schema](schema.md#indexes-and-checks) · [Indexing](indexing.md)

Default Home ordering is dynamic **Frequency** ranking. Never persist `frequency_score` in SQLite; time decay invalidates stored scores continuously. Compute scores in Rust against one captured `rank_now` UTC millisecond snapshot with zero database or WAL writes on read.

## Home Frequency formula and numerical examples

Authoritative constants (`update_weight = 1.0`, `update_half_life = 7 days`), usage-counting events and pin-grouping rules live in [Frequency ranking](../requirements/retrieval.md#frequency-ranking). With those defaults:

```text
score = ln(1 + usage_count) + 2^(-update_age / 7 days)
```

| `usage_count` | Updated now (`0 d`) | Updated `7 days` ago | Updated `28 days` ago |
| ---: | ---: | ---: | ---: |
| `0` | `1.000` | `0.500` | `0.063` |
| `1` | `1.693` | `1.193` | `0.756` |
| `5` | `2.792` | `2.292` | `1.854` |
| `20` | `4.045` | `3.545` | `3.107` |
| `100` | `5.615` | `5.115` | `4.678` |

Implications:

- A newly edited unused item (`1.000`) outranks an untouched item used once 28 days ago (`0.756`).
- An item with 20 uses still outranks a brand-new edit after 28 days (`3.107` vs `1.000`).
- Advancing `rank_now` by one half-life halves only the recency term; `usage_count` never decays.
- Equal-score ties break by newest `updated_at`, then ascending stable `id`. Reversing Frequency reverses only `score`.

## Metadata ownership

Maintain two separate in-memory vectors so locking wipes secret metadata immediately without scanning ordinary entries:

```mermaid
flowchart TD
    plain_meta["PlainMetadata (loaded once at startup from idx_items_rank_meta)<br/>id (i64)<br/>kind (Note | Snippet)<br/>pinned (bool)<br/>usage_count (u64/i64)<br/>updated_at (i64 UTC ms)"]
    secret_meta["Secret metadata (unlocked only; wiped on lock)"]
    rust_scoring["Rust scoring"]
    cached_order["cached_order (Vec&lt;ItemId&gt;)"]
    visible_page["Visible page batch query"]

    plain_meta -->|"ordinary metadata"| rust_scoring
    secret_meta -->|"unlocked only"| rust_scoring
    rust_scoring --> cached_order
    cached_order --> visible_page
```

- **`plain_meta`:** loaded once at startup from the partial covering index `idx_items_rank_meta ON items(deleted_at, kind, pinned, usage_count, updated_at, id) WHERE deleted_at IS NULL AND kind != 'secret'` ([Frequency ranking](../requirements/retrieval.md#frequency-ranking)). Keep the query predicate identical to the index predicate. Update in memory after committed ordinary writes, usage increments, Trash, restore, purge and import.
- **`secret_meta`:** populated only on vault unlock from decrypted payloads (`id`, `pinned`, `usage_count`, `updated_at`). Never write to ordinary SQLite tables, temp tables, indexes or logs. Zeroize/clear immediately on lock along with `cached_order`.

## Full Home ranking lifecycle

1. **Capture `rank_now`:** sample one UTC millisecond timestamp per pass. Never call the clock per item.
2. **Filter eligible metadata:** read `plain_meta` (plus `secret_meta` when unlocked) and apply collection/filter predicates before scoring.
3. **Score in memory:** compute `(idx, pinned, score, updated_at)` tuples using the exact formula from [Frequency ranking](../requirements/retrieval.md#frequency-ranking) (no factored or precomputed `exp` caches).
4. **Group pins:** place pinned ahead of unpinned **only** on unfiltered Home; order by score within each group.
5. **Sort and tie-break:** run `sort_unstable_by` (score direction per active toggle, then `updated_at DESC`, then `id ASC`). Top-`K` first-paint (`select_nth_unstable_by(K)` + sorting the prefix) is valid only if scrolling past `K` reuses the same `rank_now` snapshot.
6. **Cache ordered IDs:** store the sequence in `cached_order` for the active view with **zero database or WAL writes**.
7. **Hydrate visible slice only:** batch-fetch card metadata and bounded source excerpts for visible IDs, restoring `cached_order` sequence after lookup.
8. **Invalidate and preserve anchors:** mark `dirty = true` only on committed changes to membership, `pinned`, `usage_count` or `updated_at`. Defer reordering during active scrolling or interaction until explicit refresh or return. Restore selection and scroll anchor by stable ID.

If an in-memory mirror update fails after commit, discard `plain_meta` and `cached_order` and reload `plain_meta` from SQLite on the worker before serving the next Home view.

## Mixed ordinary and unlocked-secret ranking

Merge ordinary and unlocked-secret records through one shared Rust comparator so global ordering never depends on storage source:

- **Home Frequency:** filter each source, score at the same `rank_now`, sort together with `(pinned group on unfiltered Home, score, updated_at DESC, id ASC)`, then paginate from `cached_order`.
- **Search relevance:** combine ordinary `item_fts` hits with unlocked-secret in-memory matches:
  1. Primary/heading matches (`title`/`name` or `tags`) ahead of secondary-field-only matches.
  2. Most recent `updated_at` (`DESC`).
  3. Ascending stable `id` (`ASC`).
  - Explicit non-Relevance sorts (`Updated`, `Created`, `Title`, `Deleted`, `Permanent deletion`) compare both filtered sources together before paging.
- **No pre-limiting before merge.** Never apply `LIMIT` to ordinary results before filtering and merging unlocked secrets.
- **Lock teardown.** On lock, wipe `secret_meta`, drop `cached_order` and any merged order containing secret IDs, recompute from `plain_meta` only, and apply the [two-layer filter rules](../requirements/retrieval.md#stackable-filters).

## Acceptance criteria

- Home load and refresh perform zero SQLite/WAL writes and never persist `frequency_score`.
- At a fixed `rank_now`, `usage_count` values `0, 1, 5, 20, 100` at ages `0, 7, 28` days match the reference formula within floating-point tolerance; advancing `rank_now` by 7 days halves only the recency term.
- Tied scores sort by newest `updated_at`, then ascending stable `id`; reversing Frequency reverses only `score`.
- Pin grouping applies only on unfiltered Home; Search, filtered views and Trash never group pins.
- Mixed ordinary and unlocked-secret collections produce identical global order regardless of storage source; lock immediately clears every secret ID from `cached_order` and wipes `secret_meta`.
- Scrolling past a top-`K` window reuses the same `rank_now` snapshot so items never jump or duplicate across pages.
- Record actual `plain_meta` + `secret_meta` RSS and scoring p95 on 10k/50k fixtures per [verification](verification.md).
