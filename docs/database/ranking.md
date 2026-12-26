# Ranking

[Database](../DATABASE.md) · [Frequency ranking rules](../requirements/retrieval.md#frequency-ranking) · [Retrieval](retrieval.md) · [Schema](schema.md#indexes-and-checks) · [Indexing](indexing.md)

Stash's default Home ordering is dynamic **Frequency** ranking, not the timestamp-ordered list measured by [`stash-sqlite-lab`](evidence.md). Do **not** persist `frequency_score` in SQLite: time decay continuously invalidates stored scores. Compute scores in Rust against one captured `rank_now` UTC snapshot with zero database writes on read.

**Evidence status.** The lab did not benchmark dynamic Frequency scoring or mixed ordinary/unlocked-secret ranking. The in-memory architecture, metadata layout and 48-byte estimate below are **proposed engineering designs** pending a dedicated production-shaped benchmark.

## Home Frequency formula and numerical examples

The authoritative formula, named constants (`update_weight = 1.0`, `update_half_life = 7 days`), usage-counting events and pin-grouping rules live in [Frequency ranking](../requirements/retrieval.md#frequency-ranking). With those initial defaults:

```text
score = ln(1 + usage_count) + 2^(-update_age / 7 days)
```

Illustrative values (computed at the initial defaults; not stored in SQLite):

| `usage_count` | Updated now (`0 d`) | Updated `7 days` ago | Updated `28 days` ago |
| ---: | ---: | ---: | ---: |
| `0` | `1.000` | `0.500` | `0.063` |
| `1` | `1.693` | `1.193` | `0.756` |
| `5` | `2.792` | `2.292` | `1.854` |
| `20` | `4.045` | `3.545` | `3.107` |
| `100` | `5.615` | `5.115` | `4.678` |

Implications for implementation:

- A newly edited unused item (`1.000`) outranks an untouched item used once 28 days ago (`0.756`).
- An established item with 20 uses remains well above a brand-new edit (`3.107` vs `1.000` even after 28 days).
- Advancing time by one half-life halves only the recency term; cumulative `usage_count` never decays.
- Equal-score ties break by newest `updated_at`, then ascending stable `id`. Reversing Frequency reverses only `score`.

## Metadata ownership and memory estimate

Maintain two separate lightweight vectors in Rust so locking can wipe secret data instantly without scanning ordinary entries:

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

- **`plain_meta`:** loaded once at startup from the partial covering index `idx_items_rank_meta` (exact columns and predicate defined in [Frequency ranking](../requirements/retrieval.md#frequency-ranking)). Updated in memory after committed ordinary writes, usage increments, Trash, restore, purge and import.
- **`secret_meta`:** populated only on vault unlock from decrypted payloads (`id`, `pinned`, `usage_count`, `updated_at`). Never written to ordinary SQLite tables, temp tables, indexes or logs. Immediately zeroized/cleared on lock together with `cached_order`.
- **Memory estimate (not measured).** At 10,000 items, a hypothetical 48-byte metadata entry occupies `480,000 bytes` (`≈ 480 KB` decimal / `469 KiB`) before allocator/vector overhead. That is a back-of-the-envelope estimate, not a measured RSS allocation; verify actual memory with the 10k/50k benchmark.

## Full Home ranking lifecycle

1. **Capture `rank_now`:** sample one UTC millisecond timestamp for the pass. Never call the clock per item.
2. **Select eligible metadata:** read `plain_meta` (plus `secret_meta` while unlocked) and apply any active collection/filter predicates before scoring.
3. **Score in memory:** compute `(idx, pinned, score, updated_at)` tuples using the exact formula from [Frequency ranking](../requirements/retrieval.md#frequency-ranking) (avoid factored or precomputed `exp` caches).
4. **Group pins:** put pinned items ahead of unpinned items **only** on unfiltered Home. Apply score ordering inside each group.
5. **Sort and tie-break:** sort with `sort_unstable_by` (score direction per active toggle, then `updated_at DESC`, then ascending stable `id`). For top-`K` first-paint, `select_nth_unstable_by(K)` followed by sorting the prefix is acceptable if it reuses the same `rank_now` snapshot when scrolling past `K`.
6. **Cache ordered IDs:** store the resulting ID sequence in `cached_order` for the active view. Perform **zero database or WAL writes** during load or refresh.
7. **Hydrate visible slice only:** batch-fetch card display metadata and bounded excerpts from SQLite (or unlocked secret cache) for the visible IDs, restoring the cached order after lookup.
8. **Invalidate and preserve anchors:** mark `dirty = true` only on committed state changes that affect membership, `pinned`, `usage_count` or `updated_at`. Defer reordering during active scrolling or interaction until explicit refresh or return. Restore the selected ID and scroll anchor by stable ID across refreshes.

If an in-memory mirror update fails after a commit, discard `plain_meta` (and `cached_order`) and reload `plain_meta` from SQLite inside the worker before serving the next Home view.

## Mixed ordinary and unlocked-secret ranking

Both **Home Frequency** and **Search relevance** merge ordinary and unlocked-secret records through one shared Rust comparator so cross-type ordering is consistent and deterministic:

- **Home Frequency:** filter each source against active filters, compute scores at the same `rank_now` UTC instant, sort ordinary and unlocked-secret entries together with the identical `(pinned group on unfiltered Home, score, updated_at DESC, id ASC)` comparator, then paginate from `cached_order`.
- **Search relevance:** combine ordinary FTS5 hits with unlocked-secret in-memory matches using one shared comparator:
  1. Title and tag match count (primary/heading hits) ahead of secondary-field-only hits.
  2. Most recent `updated_at` (`DESC`).
  3. Ascending stable `id` (`ASC`).
  - When an explicit non-Relevance sort (`Updated`, `Created`, `Title`, `Deleted`, `Permanent deletion`) is selected, apply that comparator across both filtered sources before taking the global page.
- **No pre-limiting before merge.** Never apply `LIMIT` to ordinary results alone before merging with unlocked secrets or applying filters; that drops qualifying rows that would rank higher globally.
- **Lock teardown.** On lock, wipe `secret_meta`, invalidate `cached_order` and any merged order containing secret IDs, and recompute from `plain_meta` only. Follow the [two-layer filter rules](../requirements/retrieval.md#stackable-filters) so lock never leaks secret counts or secret-only tags.

## Acceptance criteria

- Home load and refresh perform zero SQLite/WAL writes and never persist `frequency_score`.
- At a fixed `rank_now` clock, items with `usage_count` `0, 1, 5, 20, 100` at ages `0, 7, 28` days match the reference formula within floating-point tolerance; advancing `rank_now` by 7 days halves only the recency term.
- Tied scores sort by newest `updated_at`, then ascending stable `id`; reversing Frequency reverses only `score`.
- Pin grouping applies only on unfiltered Home; Search, filtered views and Trash sort across all matches without pin grouping.
- A mixed collection with both ordinary and unlocked-secret items produces identical global order regardless of source storage; locking immediately removes every secret ID from `cached_order` and wipes `secret_meta`.
- Scrolling past the initial top-`K` window reuses the same `rank_now` snapshot so items do not jump or duplicate across pages.
- Benchmark actual `plain_meta` + `secret_meta` RSS and scoring p95 on 10k and 50k fixtures before declaring the 48-byte estimate or top-`K` partition verified.
