# Database retrieval

[Database](../DATABASE.md) · [Retrieval rules](../requirements/retrieval.md) · [Schema](schema.md#indexes-and-checks) · [Indexing](indexing.md) · [Ranking](ranking.md)

## Choose the access path

| Request | Execution |
| --- | --- |
| Home Frequency | Load the covering metadata projection once (`plain_meta` + unlocked `secret_meta`), maintain it after commits and apply [the exact ranking formula and ties](../requirements/retrieval.md#frequency-ranking) at one UTC instant. Cache ordered IDs in `cached_order`. Refresh without database writes. See [Ranking](ranking.md). |
| Updated, Created, Title or Trash dates | Use a bounded keyset page. Carry the last sort tuple and ID. For newest `Updated`, continue at older timestamps or larger IDs at the same timestamp. Reverse only the primary key. Use identical collation for order and cursor comparisons. See [Indexing](indexing.md#pagination-strategy). |
| Mixed ordinary and unlocked results | Filter each source, compare with one shared ordering, then take the global page. Keep the merged order scoped to the session. Avoid limiting one source before applying its filters. |
| Card or detail | Fetch metadata and bounded source excerpts for visible IDs, restoring requested order after batch lookup. Fetch full source only on demand. |

Apply [category intersections](../requirements/retrieval.md#stackable-filters) before paging. For multiple tags require all distinct selected keys. Scope tag and language suggestions to the accessible collection. Use the same scope for result counts. Group pins only on unfiltered Home. Discard cursors when filters, sort, authorization or committed membership change. Restore anchors by ID.

## Search

**Evidence status.** The [lab](evidence.md#baseline-and-limits) measured ordinary FTS5 search in a mixed 10,000-row collection with one encrypted record in ten. At 50k the Intel Mac's 109.95 ms p95 was for the common query. Validate production `item_fts`, relational tag flattening, Unicode parity, Trash body search and unlocked secret merging separately.

### Pipeline

```mermaid
flowchart TD
    user_query["User query"]
    debounce["Debounce (100–200 ms) + assign request generation"]
    tokenizer["Shared Rust tokenizer"]
    ordinary_fts["Ordinary FTS5 search (item_fts JOIN items)"]
    secret_search["Unlocked secret memory search (eligible fields only)"]
    merge_rank["Merge and rank (shared comparator)"]
    apply_sort["Apply stable ordering / explicit sort"]
    retrieve_cards["Retrieve visible cards + excerpts from original source"]

    user_query --> debounce
    debounce --> tokenizer
    tokenizer --> ordinary_fts
    tokenizer -->|"unlocked only"| secret_search
    ordinary_fts --> merge_rank
    secret_search --> merge_rank
    merge_rank --> apply_sort
    apply_sort --> retrieve_cards
```

### FTS5 mapping, Trash and repair

1. **Columns and identity.** `item_fts` is a derived FTS5 virtual table with `rowid = items.id`, `heading` generated from `title` and ordinary `tags`, and `detail` generated from `description`, `body` and snippet `language`. (The lab called this table `terms` with `tokenize='ascii'`.) Keep one row per ordinary item **including Trash** so Trash can search deleted bodies while ordinary retrieval filters `deleted_at IS NULL`.
2. **Tokenizer starting point and versioning.** Start from the lab's pretokenized `tokenize='ascii'` configuration, where Rust splits and lowercases before indexing so non-ASCII letters stay intact. Verify Unicode parity explicitly (for example `café`, `naïve`, `über`, `Straße`, `αβγδ`, `日本語`, `東京` from the lab parity fixture). Assign a tokenizer version to the schema metadata; any tokenizer rule change requires rebuilding `item_fts` from authoritative source tables before querying with the new rules.
3. **Transactional ownership.** Update `items`, `item_tags` and `item_fts` in the same write transaction (see [Writes](writes.md#commit-one-revision)). On permanent purge, delete the `item_fts` row together with the `items` row.
4. **Repair and rebuild.** Because `item_fts` is strictly disposable and derived, rebuild it deterministically from `items` joined with `tags` and `item_tags` inside a write transaction (delete/repopulate `item_fts` for every row in `items`, including Trash, then verify row-count parity with `items`). Never repair FTS by guessing from stale cached text; always regenerate from authoritative source columns.

### Prefix index decision (measured H2 result)

Do **not** enable extra FTS5 `prefix='2 3 4'` indexes in v1. In `stash-sqlite-lab` (`cc50470`, 10 measured CI cells, 10,000 rows), `prefix='2 3 4'` delivered only minimal short-query benefit while severely penalizing storage, writes and snapshots:

| Metric (`prefix` vs `baseline`, 10 CI cells) | Observed result |
| --- | --- |
| Database size | `+3,936,256 B` (`+39%`, `1.39×` across all cells) |
| Save p95 | `3.54×` median (`0.70–61.70×`) |
| Backup time (`n=1`) | `1.62×` median (`1.08–5.11×`) |
| Restore time (`n=1`) | `1.55×` median (`1.15–1.69×`) |
| Short-prefix FTS p95 | `0.96×` median (`0.68–1.04×`) |

Standard FTS5 still supports prefix matching (`"token"*`) without extra prefix tables. Keep **bounded top-k ranking** (lab `bounded` variant: `0` extra DB bytes, `common` p95 `0.97×` median, range `0.90–1.89×`; `short` p95 `0.95×`, range `0.52–0.98×`) as a conditional future optimization once production mixed ranking is benchmarked.

### Shared Rust tokenizer and identifier tests

Apply [matching and excerpt rules](../requirements/retrieval.md#search-scope-and-matching). Use one Rust tokenizer for FTS indexing, query parsing and unlocked secret matching. Split before case folding. Preserve the intact alphanumeric identifier alongside its component parts so both whole-identifier prefixes and part prefixes match. Treat blank/whitespace-only input as browsing and nonblank input yielding zero tokens as zero matches.

| Original input | Expected searchable tokens | Notes |
| --- | --- | --- |
| `read_file` | `read`, `file` | Underscore separator |
| `readFile2` | `readfile2`, `read`, `file`, `2` | Intact word + lower-to-upper + letter/digit splits |
| `HTTPServer` | Intact identifier and acronym-aware parts | Freeze exact acronym boundary rule in the tokenizer contract before shipping (lab's simple `p.is_lowercase() && ch.is_uppercase()` check does not split `HTTP` from `Server`) |
| `std::collections` | `std`, `collections` | Punctuation separator |
| `user_id_42` | `user`, `id`, `42` | Underscore + digit separation |
| `foo.bar()` | `foo`, `bar` | Punctuation stripped |

### Hostile and malformed query tests

User input must **never** enter the FTS5 `MATCH` grammar directly. Build the query string exclusively from escaped, quoted prefix terms (`"token"*`) joined by `AND`, and pass it as a bound SQL parameter.

| Raw query input | Expected behavior |
| --- | --- |
| `"` | Zero matches (no syntax error) |
| `***` | Zero matches |
| `*` | Zero matches |
| `foo OR bar` | Tokenized as literal terms `foo`, `or`, `bar` joined by `AND` (never an FTS `OR` operator) |
| `file OR missing` | Zero matches when `or` / `missing` are absent |
| `NOT` | Literal prefix term `"not"*` (never boolean negation) |
| `read_file` | Identifier-aware prefix match on `read` and `file` |
| `"file" *` | Quotes and `*` treated as separators; matches token prefix `"file"*` |
| `' ; DROP TABLE items; --` | Parameterized literal tokens; zero SQL injection |
| Whitespace only (`"  "`) | Empty-query browsing behavior for the active workspace |

### Excerpts and unlocked secret search

1. **Join and filter first.** Join `item_fts` to `items` by `rowid` and enforce collection (`deleted_at IS NULL` vs `IS NOT NULL`) and active filter predicates before ranking.
2. **Unlocked secret isolation.** Match eligible secret fields only in unlocked memory under [vault rules](vault.md#payload) (never secret values; private notes and expiry only when their respective flags are enabled). Merge both sources using the shared comparator described in [Mixed ranking](ranking.md#mixed-ordinary-and-unlocked-secret-ranking).
3. **Excerpts from original source.** Locate contextual excerpts against original `body` / `description` rather than `item_fts` columns because expanded identifier tokens change character offsets. Never excerpt private notes or secret values.

### Scope and cancellation

Debounce search input per [retrieval rules](../requirements/retrieval.md#search-scope-and-matching) (100–200 ms). Assign a monotonically increasing request generation on every change to:

- Query text
- Active filters
- Workspace (Home, Search, Trash)
- Sort field or direction
- Collection scope
- Vault session generation
- Database generation

Cancel obsolete SQLite/search work where safe, and recheck **request generation, database generation and vault session generation** before publishing **any** response—including empty results, result counts and tag/language suggestions. Cancellation is both a responsiveness mechanism and a privacy boundary: late responses from an unlocked session or prior database must never render after lock or replacement.

## Verify

Use [workspace acceptance](../requirements/acceptance/workspace.md) and these concrete checks:

- Tied `updated_at` timestamps spanning page boundaries, reversed primary-key sort direction and mixed pin groups (pin grouping only on unfiltered Home).
- Body-only match inside Trash returns the trashed item in Trash and excludes it from ordinary Search.
- All identifier and hostile query rows above (including Unicode tags, `readFile2`, `HTTPServer` once the acronym rule is frozen, quotes, literal operators, SQL injection strings, punctuation alone and whitespace).
- Ordered result IDs match identically before and after a full `item_fts` rebuild from authoritative tables.
- Delay a tag lookup across vault lock and a page fetch across database replacement; neither may repopulate the old view, counts or suggestions.
- Verify no `LIMIT` runs on ordinary results alone prior to merging unlocked secrets and applying filters.
