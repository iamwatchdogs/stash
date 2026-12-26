# Database retrieval

[Database](../DATABASE.md) · [Retrieval rules](../requirements/retrieval.md) · [Schema](schema.md#indexes-and-checks)

## Choose the access path

| Request | Execution |
| --- | --- |
| Home Frequency | Load the covering metadata projection once, maintain it after commits and apply [the exact ranking formula and ties](../requirements/retrieval.md#frequency-ranking) at one UTC instant. Cache ordered IDs. Refresh without database writes. |
| Updated, Created, Title or Trash dates | Use a bounded page. Carry the last sort tuple and ID. For newest Updated, continue at older timestamps or larger IDs at the same timestamp. Reverse only the primary key. Use identical collation for order and cursor comparisons. |
| Mixed ordinary and unlocked results | Filter each source, compare with one shared ordering, then take the global page. Keep the merged order scoped to the session. Avoid limiting one source before applying its filters. |
| Card or detail | Fetch metadata and bounded source excerpts for visible IDs, restoring requested order after batch lookup. Fetch full source only on demand. |

Apply [category intersections](../requirements/retrieval.md#stackable-filters) before paging. For multiple tags require all distinct selected keys. Scope tag and language suggestions to the accessible collection. Use the same scope for result counts. Group pins only on unfiltered Home. Discard cursors when filters, sort, authorization or committed membership change. Restore anchors by ID.

## Search

1. Apply [matching and excerpt rules](../requirements/retrieval.md#search-scope-and-matching). Use one Rust tokenizer for indexing, queries and unlocked matching. Split before case folding. Preserve intact identifiers and parts. Treat blank input as browsing and nonblank input with no tokens as zero matches.
2. Generate ordinary FTS5 `heading` from title and tags, `detail` from description, source and snippet language. Use the lab's pretokenized ASCII tokenizer configuration as the starting point. Verify Unicode parity. Version tokenizer changes and rebuild from source before using the new rules.
3. Bind an AND expression built only from escaped, quoted prefix tokens. Interpret operators and quotes as user text under the tokenizer. Join by row ID and enforce collection and retention predicates before ranking. Keep trashed ordinary records indexed until purge so Trash can search bodies.
4. Match eligible secret fields only in unlocked memory under [vault rules](vault.md#payload). Combine both sources with the same title/tag priority, then newest update and ascending ID for relevance ties. Apply an explicit alternative sort when selected. Locate excerpts against original source because expanded token offsets can differ.
5. Debounce per the retrieval contract. Increment the request generation on query, selection, workspace, filter or sort changes. Cancel obsolete work where safe. Recheck request, database and vault generations before publishing even an empty result or suggestion.

## Verify

Use [workspace acceptance](../requirements/acceptance/workspace.md). Include tied timestamps spanning pages, reversed direction, mixed pin groups, a body-only Trash match, Unicode tags, `readFile2`, quotes, literal operators and punctuation alone. Compare ordered IDs before and after FTS rebuild. Delay a tag lookup across lock and a page fetch across restore. Neither may repopulate the old view.
