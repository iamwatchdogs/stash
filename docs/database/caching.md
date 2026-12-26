# Memory and invalidation

[Database](../DATABASE.md) · [Resource limits](../REQUIREMENTS.md#resource-budgets) · [Retrieval](retrieval.md)

## Cache only what can be rebuilt

| Layer | Owner and bound | Invalidate or release |
| --- | --- | --- |
| Filesystem cache | OS-managed. Report whether measurements reused warm pages. | A process restart does not establish a cold disk. |
| SQLite pages | Start at the SQLite default per connection, mmap off. | Count every additional connection when budgeting. Close handles at replacement. |
| Prepared statements | Small per-connection cache for hot fixed SQL shapes. Bind values anew. | End each cursor promptly. Reprepare after schema changes. |
| Ordinary ranking vector | Compact scalar metadata per live ordinary item. | Mirror committed changes. Reload on restore or lost coherence. |
| Unlocked ranking and tags | Separate session-owned sensitive buffers. | Wipe on lock and replacement. Rebuild only after authorization. |
| Ordered IDs | Active collection, sort, filters, query, ranking instant and generations. | Recompute on relevant writes, refresh or scope change. Keep the anchor by ID. |
| Card pages | Visible slice and bounded lookahead. Key by identity and revision within the authorized view. | Evict superseded pages, changed membership and stale excerpts. |
| Bodies and rendering | Active editor/detail and bounded previews. Key rendering by revision and options. | Discard when superseded. Keep recoverable drafts separately. |
| Secret plaintext | Only what the authorized operation needs. | Release temporary copies promptly. Revoke all views and zeroize owned buffers on lock. |

Do not persist a second application cache. If a commit succeeds but cache repair fails, mark derived state unusable and reload. Rolling back the displayed value alone would contradict SQLite. Failed writes leave committed caches unchanged.

## Budget and test

Treat 10–25 MB of additional database-related memory at 10k items as a **planning estimate**, excluding transient credential derivation. Measure a process baseline before opening storage, after ranking load, after paging and after settling. Track unlock peak separately. The product budget applies to the whole application including fonts, editors and rendering.

Replay unchanged pages, alternating edits, tag filters, rapid scrolling, repeated unlock/lock and database replacement. Track cache hits, misses, evictions, retained bytes, SQLite memory and process RSS at consistent points. Compare against a fresh query after each mutation. Verify a stale callback cannot refill an evicted sensitive entry. Sample idle usage and growth over the full product soak. End RSS alone misses peaks and allocator retention can outlive the data.
