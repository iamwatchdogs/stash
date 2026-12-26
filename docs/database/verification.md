# Qualification and remaining experiments

[Database](../DATABASE.md) · [Lab evidence](evidence.md) · [Release scenarios](../REQUIREMENTS.md#release-acceptance)

These are proposed validation priorities. P0 resolves storage and privacy contracts before freezing them. P1 informs optimization and release readiness. Product acceptance requirements apply regardless of priority.

## P0 · Before freezing the contracts

| Workload | Required observation |
| --- | --- |
| Production schema | Create both item families, purge and reopen. Verify the allocator, tag collisions, reminder state and versioned credential envelopes on fresh and migrated databases. |
| Home Frequency | Compare full and paginated ordering against exact scoring at a fixed instant, after a half-life and after counted uses. Check pinned groups, descending and reversed ties, preserved anchors and zero database writes on refresh. |
| Relational tags and stacked filters | Cross Unicode spelling variants, spaces, multiple required tags, type and language unions, Trash-only tags and orphan cleanup. Compare every page and suggestion to a reference set. |
| Mixed ranking | Merge ordinary and unlocked items with ties across page boundaries. Apply every private flag combination. Lock during ranking. Verify exact accessible IDs, no hidden counts and no stale tag or excerpt. |
| Pending secret mutation | Pause before commit authorization and after commit before delivery. Race manual and timer locks with save, usage changes and PIN rewrap. Reopen and verify only authorized durable changes survive. |
| Interrupted replacement | Kill at every [marker phase](backup.md#crash-recovery-matrix), including individual sidecar moves. Reopen twice. Expect one complete collection or a safe stop on ambiguity. |
| Migration failure | For each supported starting schema inject disk, constraint and process failure before and after the version update. Verify rollback, preserved backup, clean retry, foreign file rejection and downgrade refusal. |

## P1 · Before drawing release conclusions

| Workload | Evidence to collect |
| --- | --- |
| Typing | Replay realistic pauses across debounce options, explicit saves, navigation and mid-burst kills. Compare committed writes, draft loss window and time to save the last edit. |
| Large sources | Vary Markdown and code lengths independently of row count. Measure list versus detail I/O, excerpt cost and body allocation. |
| Cache churn | Interleave edits, refreshes, deletion, lock and replacement. Compare hit rates, retained bytes and ordered results with uncached reads. |
| Fair concurrency | Repeat serial and reader-worker runs with identical completed operations. Report cancellation, starvation, queue age and Windows tails separately. |
| WAL and backups | Hold a reader while saving, purging and taking snapshots. Record WAL peak, checkpoint progress after reader release, retries, cancellation and restored content. |
| Soak | Measure idle CPU, settled RSS and 30-minute growth through repeated workloads and lock cycles. Record transient unlock peaks separately. |
| Startup | Measure cold and warm launches to interactive desktop across supported targets. Document OS cache state, cleanup and migration costs. Separate rendering and database time. |

## Memory hypotheses

The 48-byte ranking entry estimate gives 480,000 bytes at 10k items before capacity, sorting and allocator overhead. Measure actual entry layout, vector capacity and temporary allocations. Compare incremental storage RSS with the exploratory 10–25 MB range, isolating transient key derivation. Neither estimate is an acceptance threshold. Apply the [whole-app limits](../REQUIREMENTS.md#resource-budgets).

## Qualify a change

1. Use disposable empty, 1k, 10k and stress-scale 50k collections. Include tied times, long bodies, identifier punctuation, Unicode tags, overlapping filters, encrypted secrets and overdue Trash. Fix clock and logical input across variants. Keep keys and nonces fresh.
2. Assert matching ordered IDs, counts and excerpts against a simple reference. Measure initial cursor acquisition separately from page traversal. Capture `EXPLAIN QUERY PLAN` for the exact projections and predicates. Verify index use and unexpected sorts without asserting SQLite's entire plan string.
3. Exercise concurrent typing, saving, searching, lock, retention and backup. Delay and cancel work at transaction boundaries. Reopen after process kills, check integrity, foreign keys, FTS parity and secret markers. Process kills do not simulate power failure.
4. Record build revision, target, CPU, memory, filesystem, OS image, toolchain, SQLite version, settings, sample counts and cache state. Separate clean builds from rebuilds and diagnostic traces from timed runs. Report p50/p95/p99, completed operations, RSS, DB/WAL bytes and failures. Thirty hot samples give noisy tails. Single snapshots give no latency distribution.
5. Compare the integrated app against the product budgets. Measure actual interactive startup, input latency, idle CPU/RAM and soak growth. A headless reopen or process RSS sample cannot establish these passes. Record untested cases explicitly.

## Evidence to retain

Record the fixture, clock, expected outcome, observed result, revision, runner, command, sample counts and redacted trace location for each case. Include failures, cancellations and unsupported combinations. Distinguish measured passes, failures and untested cases. Never average away a wrong result, a leaked marker, an invalid snapshot or a platform exceeding a hard limit.
