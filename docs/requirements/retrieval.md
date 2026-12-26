# Retrieval

[Requirements](../REQUIREMENTS.md) · [Workspace controls](../design/workspace.md)

## Search scope and matching

Start with accessible items in the current collection. Exclude deleted items from ordinary results and active items from Trash. Apply filters, match the query, then sort. Treat whitespace-only input as empty. Debounce typing by 100–200 ms. Cancel obsolete requests or discard their results when the query, selection, filters, workspace or vault state changes.

Use SQLite FTS5 for notes and snippets. Match unlocked secrets in memory. Search titles, tags and descriptions across all types. Also search Markdown bodies, snippet code and language, and secret field labels. Match private notes and expiry only with their respective saved search flags. For expiry, tokenize the local date and time as `YYYY-MM-DD HH:mm`. Never match secret values. An explicit expiry filter tests status independently of text indexing.

Use case-insensitive prefix matches at word and programming identifier boundaries. Match `auth` in `authentication` and `file` in `read_file`. Tokenize before case folding. Split on whitespace, punctuation, underscores, lower-to-upper case transitions and letter/digit boundaries. Index the intact alphanumeric word alongside its parts so `readFile2` matches `readfi`, `file` and `2`. Apply the same rules in FTS5 and memory. Require every query term to match a token prefix somewhere in the item, in any order and across eligible fields. Quotes are separators. Never interpret user input as FTS operators or phrase syntax. Nonblank punctuation alone yields no matches.

Rank title and tag matches above body and secondary fields. Use consistent ranking across item types. Resolve equal relevance by most recent update, then stable ID.

Generate bounded excerpts from saved data without fetching every full body. On Home start at the beginning. In Search center the excerpt on a matching body passage when available. Preserve basic Markdown formatting or syntax colors where practical. Never excerpt private notes or secret values. [Highlighting](../design/preferences.md#appearance) is independent of excerpt selection.

## Stackable filters

An empty category imposes no restriction. Combine categories with AND. Combine multiple types or languages with OR. Require every selected tag. These choices filter the collection. Card selection remains single.

| Category | Values and conditions |
| --- | --- |
| Type | Notes, Snippets, Secrets. Clearing type selection includes all accessible types. |
| Tags | Existing accessible tags. |
| Language | Languages used by saved snippets. Any selection limits matches to snippets. |
| Pinned | Require a pinned item when enabled. |
| Expiry | Select any combination of Expired, Upcoming and No expiry. Combine with OR. Expired includes the exact deadline. Limits matches to unlocked secrets. Upcoming means a future expiry. Any active `Expiry` selection is a pure secret scope on lock. |

Disable incompatible choices and keep them visible. Give each a short tooltip on hover and keyboard focus. Expose the reason to assistive technology. For example, “Language is available only for snippets.” For example, Notes alone disables Language and Expiry. Language and Expiry exclude each other. With a mixed type selection, enable a category if its type is included. Applying it narrows the intersection. Never silently clear a conflicting selection. Let the user remove it first.

Selecting Secrets while locked starts setup or unlock. On lock, apply a two-layer filter rule separating **in-session saved workspace state & Back history** (which never retain secret-only scopes) from the **current temporary in-memory view** (which is preserved across Home ↔ Search switches, dropped on other navigation such as Back, Settings, Help, Trash or Editor, dropped on Escape on a locked scope, and dropped on quit; all filters reset on restart per [Data lifecycle](lifecycle.md#startup-and-shutdown)):

| Active filter on lock | Current in-memory view | In-session saved state & Back history | Destination |
| --- | --- | --- | --- |
| `Type = [Secrets]` | Keep temporarily behind **Unlock** / **Clear filters** | Remove `Secrets` | Locked view + lock toast |
| `Expiry = [...]` (any `Type`) | Keep temporarily behind **Unlock** / **Clear filters** | Remove `Expiry` (and `Secrets` if present); ordinary shared tags remain | Locked view + lock toast |
| Mixed `Type` (e.g., `[Notes, Secrets]`, no `Expiry`, no secret-only tag) | Show accessible types + inline banner (*“Secrets are hidden while locked.”* + **Unlock**; no secret count); keep `Secrets` temporarily in memory so **Unlock** re-adds it | Remove `Secrets`, keep accessible types | Filtered accessible results + `"Vault locked."` toast |
| Shared/ordinary `Tags` (present on ≥ 1 accessible item in the current collection) | Keep tag filter, re-run against accessible items only (no secret count) | Keep tag filter | Filtered accessible results + lock toast |
| Any secret-only `Tag` (present on 0 accessible items in the current collection) | Immediately clear from memory and clear the query | Immediately remove from saved state & Back history | Redirect to unfiltered Home (or unfiltered Trash when locking in Trash) + `"Vault locked."` toast (or higher-priority draft-loss toast) |

Clearing a secret-only tag and redirecting takes strict precedence over `Type = [Secrets]`, `Expiry` and mixed `Type` so neither tag name nor existence is ever leaked. Never show *“No items match these filters”* or a secret-specific **Unlock** prompt for a secret-only tag. Trash applies the same two-layer rules independently against Trash items. On lock, also invalidate secret-only suggestions, counts and cached results. The closed **Filter** button counts visible active filters only. When locking while inside the Editor, return to the stripped saved workspace state (or unfiltered Home if a secret-only tag had been active).

## Sorting and persistence

| State | Default |
| --- | --- |
| Home, including after scrolling | Frequency, highest first |
| Search with empty input | Updated, newest first |
| Trash with empty input | Deleted, newest first |
| First nonempty query in Search or Trash | Relevance, strongest first |

Offer Frequency, Updated, Created and Title in ordinary collections. In Trash offer Deleted, Permanent deletion, Updated, Created and Title. Add Relevance only for a nonempty query. Start Title in ascending order and Permanent deletion with the earliest deadline. Start other date sorts with the newest item. Allow reversal of every sort except Relevance. Hide the direction toggle for Relevance. Reverse only the primary key. Use ascending stable ID for ties after any specified secondary key.

Pinning groups items ahead of unpinned items only on unfiltered Home. Apply the chosen sort inside each group. Search, filtered views and Trash sort across all matches. Keep the creation action outside ranking.

Retain an explicit sort while editing a nonempty query. Clearing it restores the workspace's empty-query default. Changing or clearing filters preserves the query, sort and direction. Share filters between Home and Search (including a temporary in-memory locked secret scope while staying inside Home/Search, dropped on other navigation or quit). Keep Home's sort separately. Restore it on return. Keep Trash independent. Clear temporary state and restore defaults on restart.

## Frequency ranking

Persist only `usage_count` and `updated_at` (plaintext for notes and snippets; inside the encrypted payload for secrets). Do not persist `frequency_score`. Count each successful explicit content copy, individual secret value copy and full-page open once. Do not count selection, preview, rendering, failed copies, searching, edits or autosave as uses. A use alone never changes `updated_at`. Opening or copying in Trash never changes usage count, update time or ordinary ranking.

Use the following baseline model. Define the weight and positive half-life as named application constants. Use the same time unit for age and half-life. Start with `update_weight = 1.0` and `update_half_life = 7 days`. Tune against representative collections. Both are internal constants. Do not expose them in v1 Settings.

```text
update_age = max(0, now - updated_at)
recency = update_weight * exp(-ln(2) * update_age / update_half_life)
frequency_score = log1p(usage_count) + recency
```

The count is cumulative. The edit bonus halves each half-life. Keep the plain exact formula; do not persist `frequency_score` or add factored/precomputed `exp` caching.

Compute scores dynamically in memory against a single `rank_now` UTC snapshot with zero database writes on read:

- Maintain two lightweight in-memory metadata vectors: `plain_meta` loaded once at startup from the partial covering index `idx_items_rank_meta ON items(deleted_at, kind, pinned, usage_count, updated_at, id) WHERE deleted_at IS NULL AND kind != 'secret'`, and `secret_meta` loaded on vault unlock and wiped immediately on lock (along with `cached_order`).
- Update `usage_count` and/or `updated_at` in SQLite on committed write paths only (create, edit, autosave, copy or full-page open outside Trash, pin, delete, restore, purge, import, and backup restore reload), mirror the committed change in RAM, and mark `dirty = true`.
- On Home load or explicit refresh (when `dirty` or `rank_now` advances), score `plain_meta` (plus `secret_meta` while unlocked) into compact tuples `(idx, pinned, score, updated_at)` and sort with `sort_unstable_by` (or partition with `select_nth_unstable_by(K)` and sort the top `K`, reusing the same `rank_now` snapshot if scrolling past `K`). Group pinned items ahead of unpinned only on unfiltered Home. Reversing Frequency reverses only `score`.
- Cache the ordered ID list in `cached_order` for the active view and paginate display metadata and bounded excerpts from SQLite for the visible slice only.

Resolve ties by newest `updated_at`, then ascending stable ID. Defer reordering during interaction until refresh or return. Restore the visible scroll anchor by ID. Compute secret scores only while unlocked.

## Verification

Run these examples in the ordinary collection. Use [separate Trash tests](acceptance/lifecycle.md) for deleted items.

- Select Rust and Python with tags `backend` and `database`. Only snippets in either language with both tags qualify.
- Search for a body match, disable highlighting and verify the excerpt remains centered. Override relevance, extend the query, then clear it. Verify both sort transitions.
- Compare items with equal counts and different update times. Advance one half-life. Only the recency contribution halves. Copy an old item and verify its modification time stays fixed.
- Lock during a private-note search. Verify that no result, tag suggestion, count or pending response discloses a secret.
