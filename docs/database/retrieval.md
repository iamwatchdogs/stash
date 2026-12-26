# Database retrieval

[Database](../DATABASE.md) · [Retrieval rules](../requirements/retrieval.md) · [Schema](schema.md#indexes-and-checks) · [Indexing](indexing.md) · [Ranking](ranking.md) · [Evidence](evidence.md#prefix-measurements)

## Choose the access path

| Request | Execution |
| --- | --- |
| Home Frequency | Load the covering metadata projection once (`plain_meta` + unlocked `secret_meta`), update it after commits, and score at one UTC instant per [Ranking](ranking.md). Cache ordered IDs in `cached_order`. Zero writes on read. |
| Updated, Created, Title or Trash dates | Bounded keyset page carrying `(sort_key, id)`. For newest `Updated`, continue at `updated_at <= ?1 AND (updated_at < ?1 OR id > ?2)`. Reverse only the primary key. Match collation between `ORDER BY` and cursor predicates. See [Indexing](indexing.md#pagination-strategy). |
| Mixed ordinary and unlocked results | Filter each source first, compare with one shared ordering, then take the global page. Keep merged order scoped to the session. Never apply `LIMIT` to one source before filtering and merging. |
| Card or detail | Fetch metadata and bounded source excerpts for visible IDs, restoring requested order after batch lookup. Fetch full `body` only on demand. |

Apply [category intersections](../requirements/retrieval.md#stackable-filters) before paging. Multi-tag filters match all distinct selected `tags.normalized_name` keys (and unlocked secret canonical tags). Scope tag suggestions, language suggestions and result counts to the accessible collection. Group pins only on unfiltered Home. Discard cursors when filters, sort, authorization or committed membership change. Restore scroll anchors by stable ID.

## Search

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

1. **Columns and identity.** `item_fts(rowid, heading, detail)` is a derived FTS5 virtual table with `tokenize = 'ascii'` and `rowid = items.id`. Build `heading` from `title` and ordinary `tags.display_name` (joined through `item_tags`), and `detail` from `description`, `body` and snippet `language`. Keep one row per ordinary item **including Trash** so Trash searches deleted bodies while ordinary retrieval filters `items.deleted_at IS NULL`.
2. **Pretokenization and versioning.** Rust emits space-separated, normalized, case-folded tokens before writing to `item_fts` so FTS5's `ascii` tokenizer keeps non-ASCII letters intact (verify `café`, `naïve`, `über`, `Straße`→`strasse`, `αβγδ`, `日本語`, `東京`). Track a tokenizer version in schema metadata; any tokenizer rule change requires rebuilding `item_fts` from authoritative tables before querying.
3. **Transactional ownership.** Update `items`, `item_tags`, orphan `tags` and `item_fts` in one write transaction ([Commit one revision](writes.md#commit-one-revision)). On permanent purge, delete the `item_fts` row with the `items` row.
4. **Repair and rebuild.** Rebuild `item_fts` deterministically inside a write transaction by clearing and repopulating every row from `items` joined with `item_tags` and `tags` (including Trash), then assert rowid parity with `items`. Never repair from cached text.

### Prefix index decision

Do **not** enable FTS5 `prefix='2 3 4'` in v1; extra prefix tables inflate DB size, saves and backups for negligible short-prefix gain ([evidence](evidence.md#prefix-measurements)). Standard FTS5 supports `"token"*` prefix queries directly. Treat bounded top-k ranking as a conditional optimization only after production mixed-ranking benchmarks confirm parity and gain.

### Shared Rust tokenizer

Apply [matching rules](../requirements/retrieval.md#search-scope-and-matching) using one Rust function `tokenize(input) -> Vec<String>` for `item_fts` indexing, query parsing and unlocked secret matching.

**Exact algorithm (run in order):**

1. **Normalize.** Apply Unicode NFC normalization so composed and decomposed forms (e.g. `café` vs `cafe\u{0301}`) match identically.
2. **Segment into intact runs.** Split on every character where `!ch.is_alphanumeric()`, discarding separators (whitespace, punctuation, symbols, `_`, `:`, `.`, `(`, `)`, `"`, `*`, `'`, `-`, `/`). Each maximal contiguous `is_alphanumeric()` slice is one **intact run**. Note that Rust's `is_alphanumeric()` is partitioned by `is_alphabetic()` and `is_numeric()`.
3. **Split parts before case folding.** Within each intact run of scalar values `c[0..n]`, start a new part before `c[i]` (`i > 0`) when any rule holds:
   - **Digit boundary:** `c[i-1].is_numeric() != c[i].is_numeric()` (letter ↔ digit transition in either direction; uses Rust `char::is_numeric()`, i.e. Unicode `Nd | Nl | No`, so CJK ideographs like `京` stay alphabetic and `東京` stays intact).
   - **Lower-to-upper boundary:** `c[i-1].is_lowercase() && c[i].is_uppercase()`.
   - **Acronym boundary:** `c[i-1].is_uppercase() && c[i].is_uppercase()` and `c[i+1]` exists with `c[i+1].is_lowercase()` (splits before the final uppercase letter starting a lowercase word after an uppercase run).
   - Caseless scripts (`日本語`, `東京`) and uniform-case runs (`αβγδ`) stay intact.
4. **Full Unicode case folding and deduplication.** Apply **full Unicode case folding** (e.g. `ß` → `ss`, `É` → `é`, `Σ`/`ς` → `σ`) to the intact run and to each part. Emit the folded intact run followed by each folded part, deduplicating identical tokens in order (so single-part runs emit once).

**Query construction:**

- Blank/whitespace-only raw input → empty-query browsing (do not run `MATCH`).
- Nonblank raw input yielding zero tokens → zero matches immediately (do not run `MATCH`).
- Otherwise run the exact same `tokenize()` on the raw query, deduplicate tokens preserving order, escape any `"` as `""`, format each as `"{token}"*`, join with ` AND `, and pass as a bound SQL parameter to `item_fts MATCH ?1`.
- Because `tokenize()` emits both the intact token and its split parts for queries as well:
  - CamelCase/acronym queries (`HTTPServer`, `getHTTPResponse`, `URL2Path`) require the intact token prefix **and** every part prefix — they match the same joined identifier (and longer prefixes like `HTTPServerConfig`), not separate `http_server` / `http server` occurrences.
  - Separated queries (`http_server`, `http server`) emit only `http`, `server` and match both `HTTPServer` and `http_server`.
  - Lookahead-1 acronym splitting means mid-typing `getHTTPR` (before `e`) yields `gethttpr`, `get`, `httpr`, which does not match `getHTTPResponse` until the lowercase character arrives.

| Original input | Indexed tokens (folded, deduplicated) | Query `MATCH` expression |
| --- | --- | --- |
| `read_file` | `read`, `file` | `"read"* AND "file"*` |
| `readFile2` | `readfile2`, `read`, `file`, `2` | `"readfile2"* AND "read"* AND "file"* AND "2"*` |
| `HTTPServer` | `httpserver`, `http`, `server` | `"httpserver"* AND "http"* AND "server"*` |
| `getHTTPResponse` | `gethttpresponse`, `get`, `http`, `response` | `"gethttpresponse"* AND "get"* AND "http"* AND "response"*` |
| `URL2Path` | `url2path`, `url`, `2`, `path` | `"url2path"* AND "url"* AND "2"* AND "path"*` |
| `std::collections` | `std`, `collections` | `"std"* AND "collections"*` |
| `user_id_42` | `user`, `id`, `42` | `"user"* AND "id"* AND "42"*` |
| `foo.bar()` | `foo`, `bar` | `"foo"* AND "bar"*` |
| `Straße` | `strasse` | `"strasse"*` |

### Hostile and malformed query tests

User input must **never** enter the FTS5 `MATCH` grammar directly.

| Raw query input | Expected behavior |
| --- | --- |
| `"` | Zero matches (no syntax error) |
| `***` | Zero matches |
| `*` | Zero matches |
| `foo OR bar` | Literal terms `"foo"* AND "or"* AND "bar"*` (never FTS `OR`) |
| `file OR missing` | Zero matches when `or` / `missing` are absent |
| `NOT` | Literal prefix term `"not"*` (never boolean negation) |
| `read_file` | `"read"* AND "file"*` |
| `"file" *` | Quotes and `*` stripped as separators; `"file"*` |
| `' ; DROP TABLE items; --` | Parameterized literal tokens; zero SQL injection |
| Whitespace only (`"  "`) | Empty-query browsing for active workspace |

### Excerpts and unlocked secret search

1. **Join and filter first.** Join `item_fts` to `items` on `item_fts.rowid = items.id`; enforce `items.deleted_at IS NULL` (or `IS NOT NULL` for Trash) and active filter predicates before ranking.
2. **Unlocked secret isolation.** Run the same `tokenize()` and `starts_with` prefix matching only in unlocked memory under [vault payload rules](vault.md#payload) (`name`, `tags`, `description`, and `rows` labels addressed by 0-based array position; `private_notes` and local `YYYY-MM-DD HH:mm` `expires_at` only when opted in; never secret `value`s). Merge both sources with the shared comparator in [Mixed ranking](ranking.md#mixed-ordinary-and-unlocked-secret-ranking).
3. **Excerpts from original source.** Compute contextual excerpts against raw `items.body` / `items.description` (never `item_fts`, where expanded identifier tokens shift character offsets). Never excerpt `private_notes` or secret `value`s.

### Scope and cancellation

Debounce input by 100–200 ms. Increment a monotonic request generation on any change to: query text, active filters, workspace (Home, Search, Trash), sort field or direction, collection scope, vault session generation, or database generation.

Cancel obsolete work where safe, and recheck **request generation, database generation and vault session generation** before publishing any response — including empty results, counts and tag/language suggestions. Late responses from an old session or database must never render after lock or replacement.

## Verify

Check [workspace acceptance](../requirements/acceptance/workspace.md) plus:

- Tied `items.updated_at` across page boundaries, reversed primary-key sort, and pin grouping limited to unfiltered Home.
- Body-only match in Trash appears in Trash and not in ordinary Search.
- All identifier rows (`read_file`, `readFile2`, `HTTPServer`, `getHTTPResponse`, `URL2Path`, `std::collections`, `user_id_42`, `foo.bar()`, `Straße`), Unicode parity (`café`, `naïve`, `über`, `αβγδ`, `日本語`, `東京`, NFC composed vs decomposed), and all hostile query rows above.
- Query asymmetry: `HTTPServer` matches `HTTPServer` and excludes `http_server`; `http_server` / `http server` matches both; `url2` matches `URL2Path`; `getHTTPR` yields zero matches for `getHTTPResponse`.
- Ordered result IDs match identically before and after a full `item_fts` rebuild from authoritative tables.
- Delay a tag lookup across vault lock and a page fetch across database replacement; neither repopulates old views, counts or suggestions.
- Confirm no `LIMIT` runs on ordinary rows before filtering and merging unlocked secrets.
