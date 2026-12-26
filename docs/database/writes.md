# Writes and drafts

[Database](../DATABASE.md) · [Items and writes](../requirements/items.md) · [Frequency accounting](../requirements/retrieval.md#frequency-ranking) · [Worker ownership](runtime.md#ownership)

## Commit one revision

1. Keep the active draft, last committed values and edit generation in memory. Compare stored fields by value. Apply the [duplicate exception](../requirements/items.md#duplicate-an-item). Validate and derive missing titles using the item rules before creating a record.
2. Capture the draft generation, database generation, item ID and expected content revision. Allow one pending save per draft. First save and every secret save require explicit confirmation. Only existing ordinary items use the optional debounce in [Preferences](../design/preferences.md).
3. In a short write transaction allocate a new identity or match the expected ID, live state and revision. For a stale match preserve the draft and surface a conflict. Reject changes to saved type. Check for a no-op before updating timestamps.
4. Commit the item, tag links and corresponding [FTS row](retrieval.md#search) together. For secrets use only the [authorized encrypted write path](vault.md#lock-races). Roll back all parts on failure. Publish success only after commit.
5. Mirror committed metadata, invalidate affected orders and pages, and reapply the original query and selection by ID. If a mirror update fails, discard and reload it from SQLite. Keep later edits dirty against the new committed baseline. Resume a pending navigation only when the active generation is resolved.

| Mutation | Persisted effect |
| --- | --- |
| Create or save duplicate | New ID, fresh timestamps, revision 1, zero uses. |
| Change content, description, language, tags or pin | Advance update time and revision once. Reindex changed searchable fields. |
| No-op or cancelled draft | No writes or ranking changes. |
| Successful counted use | Increment the latest count atomically. Preserve edit revision and timestamps. Recompute ranking on the next refresh. |
| Trash or restore | Advance the ordinary revision, preserve creation, update and usage. Revalidate collection membership for every write. |

A content update never writes a stale draft's usage count. For encrypted records serialize read-modify-encrypt operations against the latest payload and merge the live count before sealing. Recheck session and membership. A failed usage update cannot undo a completed clipboard operation. Report the persistence failure without replaying the copy.

## Verify

Delay save A, edit B, complete A and attempt to leave. B must remain open and dirty. Interleave a counted copy with an edit and verify both survive. Fail after updating tags but before FTS replacement and reopen. The old source, links, search result and timestamps must agree. Run [editing acceptance](../requirements/acceptance/editing.md) including invalid input, duplication and failed exit.
