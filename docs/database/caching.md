# Memory and invalidation

[Database](../DATABASE.md) · [Resource limits](../REQUIREMENTS.md#resource-budgets) · [Retrieval](retrieval.md) · [Verification](verification.md)

## Cache only what can be rebuilt

| Layer | Owner and bound | Invalidate or release |
| --- | --- | --- |
| Filesystem cache | OS-managed. Report whether measurements reused warm pages. | A process restart does not establish a cold disk. |
| SQLite pages | Start at the SQLite default per connection, mmap off. | Count every additional connection in the budget. Close handles at replacement. |
| Prepared statements | Small per-connection cache for hot fixed SQL shapes. Bind values anew. | End each cursor promptly. Reprepare after schema changes. |
| Ordinary ranking vector | `plain_meta`: compact scalar metadata per live ordinary item. | Mirror committed changes. Reload on restore or lost coherence. |
| Unlocked ranking and tags | Separate session-owned sensitive buffers (`secret_meta`, unlocked tag set). | Wipe on lock and replacement. Rebuild only after authorization. |
| Ordered IDs | `cached_order`: active collection, sort, filters, query, `rank_now` and generations. | Recompute on relevant writes, refresh or scope change. Keep anchor by ID. |
| Card pages | Visible slice and bounded lookahead. Key by `(id, revision)` within the authorized view. | Evict superseded pages, changed membership and stale excerpts. |
| Bodies and rendering | Active editor/detail and bounded previews. Key rendering by revision and options. | Discard when superseded. Keep recoverable drafts separately. |
| Secret plaintext | Only what the authorized operation needs. | Release temporary copies promptly. Revoke all views and zeroize owned buffers on lock. |

Never persist a second application cache. If a commit succeeds but cache repair fails, mark derived state unusable and reload from SQLite — rolling back only the displayed value contradicts durable storage. Failed writes leave committed caches unchanged.

## Measurement and verification

Measure process baseline before opening storage, after ranking load, after paging and after settling. Track unlock peak separately. The product budget covers the entire application including fonts, editors and rendering; see [verification](verification.md) for qualification workloads and planning budgets.

Replay unchanged pages, alternating edits, tag filters, rapid scrolling, repeated unlock/lock and database replacement. Record cache hits, misses, evictions, retained bytes, SQLite memory and process RSS at consistent points. Compare every mutated view against a fresh query. Confirm a stale callback cannot refill an evicted sensitive entry. Sample idle usage and growth over the full product soak — end RSS alone misses peaks and allocator retention can outlive freed data.
