# Retrieval

[Requirements](../REQUIREMENTS.md) · [Workspace controls](../design/workspace.md)

## Search scope and matching

Start with accessible items in the current collection. Exclude deleted items from ordinary results and active items from Trash. Apply filters, match the query, then sort. Treat whitespace-only input as empty. Debounce typing by 100–200 ms. Cancel obsolete requests or discard their results when the query, selection, filters, workspace or vault state changes.

Use SQLite FTS5 for notes and snippets. Match unlocked secrets in memory. Search titles, tags and descriptions across all types. Also search Markdown bodies, snippet code and language, and secret field labels. Match private notes and expiry only with their respective saved search flags. Never match secret values. An explicit expiry filter tests status independently of text indexing.

Use case-insensitive prefix matches at word and programming identifier boundaries. Match `auth` in `authentication` and `file` in `read_file`. Rank title and tag matches above body and secondary fields. Use consistent ranking across item types. Resolve equal relevance by most recent update, then stable ID.

Generate bounded excerpts from saved data without fetching every full body. On Home start at the beginning. In Search center the excerpt on a matching body passage when available. Preserve basic Markdown formatting or syntax colors where practical. Never excerpt private notes or secret values. [Highlighting](../design/preferences.md#appearance) is independent of excerpt selection.

## Stackable filters

An empty category imposes no restriction. Combine categories with AND. Combine multiple types or languages with OR. Require every selected tag. These choices filter the collection. Card selection remains single.

| Category | Values and conditions |
| --- | --- |
| Type | Notes, Snippets, Secrets. Clearing type selection includes all accessible types. |
| Tags | Existing accessible tags. |
| Language | Languages used by saved snippets. Any selection limits matches to snippets. |
| Pinned | Require a pinned item when enabled. |
| Expiry | Expired, Upcoming or No expiry. Limits matches to unlocked secrets. Upcoming means a future expiry. |

Disable incompatible choices and keep them visible with an explanation. For example, Notes alone disables Language and Expiry. Language and Expiry exclude each other. With a mixed type selection, enable a category if its type is included. Applying it narrows the intersection. Never silently clear a conflicting selection. Let the user remove it first.

Selecting Secrets while locked starts setup or unlock. Locking invalidates secret-only suggestions, filters, counts and cached results. Remove sensitive selections from all saved workspace state. If a secret scope becomes unavailable, show a locked state with Unlock or Clear filters. Avoid silently broadening a constrained search.

## Sorting and persistence

| State | Default |
| --- | --- |
| Home, including after scrolling | Frequency, highest first |
| Search with empty input | Updated, newest first |
| Trash with empty input | Deleted, newest first |
| First nonempty query in Search or Trash | Relevance, strongest first |

Offer Frequency, Updated, Created and Title in ordinary collections. In Trash offer Deleted, Permanent deletion, Updated, Created and Title. Add Relevance only for a nonempty query. Start Title in ascending order and Permanent deletion with the earliest deadline. Start other date sorts with the newest item. Allow reversal. Resolve ties consistently by stable ID.

Pinning groups items ahead of unpinned items only on unfiltered Home. Apply the chosen sort inside each group. Search, filtered views and Trash sort across all matches. Keep the creation action outside ranking.

Retain an explicit sort while editing a nonempty query. Clearing it restores the workspace's empty-query default. Filter changes preserve the current sort. Share filters between Home and Search. Keep Home's sort separately. Restore it on return. Keep Trash independent. Clear temporary state and restore defaults on restart.

## Frequency ranking

Persist `usage_count`, `updated_at` and `frequency_score`. Count each successful explicit content copy, individual secret value copy and full-page open once. Do not count selection, preview, rendering, failed copies, searching, edits or autosave as uses. A use alone never changes `updated_at`. Keep Trash inspection separate from ordinary usage.

Use the following baseline model. Define the weight and positive half-life as named application constants. Use the same time unit for age and half-life. Tune the constants against representative collections.

```text
update_age = max(0, now - updated_at)
recency = update_weight * exp(-ln(2) * update_age / update_half_life)
frequency_score = log1p(usage_count) + recency
```

The count is cumulative. The edit bonus halves each half-life. Refresh effective scores at ranking time and persist refreshed values without changing modification times. Resolve ties by newest update, then stable ID. Defer reordering during interaction until refresh or return. Restore the visible scroll anchor by ID. Compute secret scores only while unlocked.

## Verification

- Select Rust and Python with tags `backend` and `database`. Only snippets in either language with both tags qualify.
- Search for a body match, disable highlighting and verify the excerpt remains centered. Override relevance, extend the query, then clear it. Verify both sort transitions.
- Compare items with equal counts and different update times. Advance one half-life. Only the recency contribution halves. Copy an old item and verify its modification time stays fixed.
- Lock during a private-note search. Verify that no result, tag suggestion, count or pending response discloses a secret.
