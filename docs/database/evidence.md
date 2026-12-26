# Evidence and verification

[Database](../DATABASE.md) · [Resource budgets](../REQUIREMENTS.md#resource-budgets) · [Release acceptance](../REQUIREMENTS.md#release-acceptance)

## What the lab established

The [pinned lab report](https://github.com/iamwatchdogs/stash-sqlite-lab/blob/692488b/README.md) contains the hypotheses, reproduction commands, runner specifications and raw tables. Ten measured cells used the same Rust revision, including two Apple Silicon retries. Windows ARM64 and Intel macOS Forge were unmeasured. Compare backends using the four paired same-host runs. Keep standard LLVM as the release baseline.

At 10,000 synthetic items the baseline deep list took 1.60–5.94 ms p95 and common search took 3.62–12.64 ms p95. The following decisions use within-cell comparisons.

| Experiment | Decision and limit |
| --- | --- |
| H1 · Pagination | Covering index and seek removed the temporary sort at about 250 KB index cost. Median list p95 ratios were 0.03 and 0.01 against baseline. Seek assumes a cursor. Measure Home Frequency separately. |
| H2 · FTS5 | Extra prefix postings added 39% database size and raised median save p95 to 3.54 times baseline. Keep regular prefix queries. Require matching ordered results and repeatable gains before introducing bounded ranking. |
| H3 · Caches | Reuse prepared statements. Keep ranking metadata bounded to necessary fields. Repeated unchanged pages overstate cache benefits. Mmap nearly doubled median end RSS. |
| H4 · Durability | WAL allowed writer progress in the contention probe. Per-save truncation reached 552 ms p95 on Windows ARM64. Preserve FULL durability. Secure deletion reduced observed remnants without guaranteeing erasure. |
| H5 · Workers | Cancelled reads inflated throughput. Measure completed reads, cancellations, starvation and write tails before adding concurrency. |
| H6 · Backup | Both variants stepped through pages. Choose yielding for retry and deadline control. Timing varied with host and step size. |
| H7 · Autosave | Four edits per burst produced one write. Replay real pauses and interrupt bursts before predicting user savings or loss windows. |

## Qualify a change

1. Use disposable empty, 1k, 10k and stress-scale 50k collections. Include tied times, long bodies, identifier punctuation, Unicode tags, overlapping filters, encrypted secrets and overdue Trash. Fix clock and logical input across variants. Keep keys and nonces fresh.
2. Assert matching ordered IDs, counts and excerpts against a simple reference. Capture `EXPLAIN QUERY PLAN` for the exact projections and predicates. Verify index use and unexpected sorts without asserting SQLite's entire plan string.
3. Exercise concurrent typing, saving, searching, lock, retention and backup. Delay and cancel work at transaction boundaries. Reopen after process kills, check integrity, foreign keys, FTS parity and secret markers. Process kills do not simulate power failure.
4. Record build revision, target, CPU, memory, filesystem, OS image, toolchain, SQLite version, settings, sample counts and cache state. Separate clean builds from rebuilds and diagnostic traces from timed runs. Report p50/p95/p99, completed operations, RSS, DB/WAL bytes and failures. Thirty hot samples give noisy tails. Single snapshots give no latency distribution.
5. Compare the integrated app against the linked budgets. Measure actual interactive startup, input latency, idle CPU/RAM and soak growth. A headless reopen or process RSS sample cannot establish these passes. Record untested cases explicitly.
