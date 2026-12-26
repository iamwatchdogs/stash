# Evidence and verification

[Database](../DATABASE.md) · [Resource budgets](../REQUIREMENTS.md#resource-budgets) · [Release acceptance](../REQUIREMENTS.md#release-acceptance)

## What the lab established

The [pinned lab report](https://github.com/iamwatchdogs/stash-sqlite-lab/blob/692488b/README.md) contains the hypotheses, reproduction commands, runner specifications and raw tables. Ten measured cells used the same Rust revision, including two Apple Silicon retries. Windows ARM64 and Intel macOS Forge were unmeasured. Compare backends using the four paired same-host runs. Keep standard LLVM as the release baseline.

## Baseline and limits

At 10,000 synthetic items each measured job ran 30 repetitions of the hot paths. Ranges below span job results. Compare each job with its own baseline because CPU model, disk and load varied even under the same runner label.

| Headless measurement | Observed | Product comparison |
| --- | --- | --- |
| Deep Updated list p95 | 1.60–5.94 ms | Inside 50 ms for this projection. Home Frequency and stacked filters remain separate tests. |
| Common / short prefix search p95 | 3.62–12.64 / 5.82–37.26 ms | Inside 100 ms. Three query shapes do not cover the search distribution. |
| Open p95 | 2.82–31.69 µs | Inside 20 ms for data access. Rendering excluded. |
| DB / WAL | 10,199,040 / 2,154,792 bytes | Simplified fixture schema with one encrypted row in ten. Measure production indexes separately. |
| Stripped harness | 2.52–3.26 MB | Application and package size remain unmeasured. |

At 50k, Intel macOS recorded 160.18 ms deep-list p95 and 109.95 ms common search p95. The other nine cells ranged from 8.39–31.72 ms and 19.79–53.48 ms respectively. Treat this as a scaling warning. Product targets apply at 10k. First reopen used a warm OS cache.

The four paired comparisons alternated Forge and LLVM on the same machine. Forge's median list ratio was 1.003 and common search 0.974, while whole-profile elapsed time was 1.083. Faster cache rebuilds on some hosts do not establish a runtime advantage. The two missing stable prebuilds contributed no timing samples.

## Hypothesis decisions

Ratios below describe candidate divided by control. For latency, smaller is better. Use the linked measurements to inspect ranges before extrapolating a median.

| Experiment | Decision and limit |
| --- | --- |
| H1 · Pagination | Covering index and seek removed the temporary sort at about 250 KB index cost. Median list p95 ratios were 0.03 and 0.01 against baseline. Seek assumes a cursor. Measure Home Frequency separately. |
| H2 · FTS5 | Extra prefix postings added 39% database size and raised median save p95 to 3.54 times baseline. Keep regular prefix queries. Require matching ordered results and repeatable gains before introducing bounded ranking. |
| H2 · Bounded ranking | Conditional. Common p95 median 0.97× ranged from 0.90× to 1.89×. Require ordered parity across page boundaries. |
| H3 · Caches | Prepared opens reached 0.68× median p95. Metadata replay hit 30 times with two misses and one invalidation. Mapped reads plus a larger cache reached 1.97× median end RSS and up to 3.50×. Avoid attributing the whole effect to mmap alone. |
| H4 · Durability | WAL allowed writer progress in all ten probes. Rollback blocked it in all ten. NORMAL reduced median save p95 to 0.68× with weaker power-loss durability. Per-save truncation cost 2.35× median, up to 31.02×. Windows ARM64 rose from 30.56 to 552.28 ms. Keep FULL and verify [deletion limits](vault.md#deletion-hygiene-and-residue-evidence). |
| H5 · Workers | Apparent throughput 1.376×, below parity on Windows. Median save p95 rose to 1.648×. In the M2 trial one actor mode finished 10 reads against 3,000 serial reads. Cancellation invalidates the equivalent-work claim. |
| H6 · Backup | Both modes stepped. Yielding gave concurrent-save p95 of 0.872× and backup p95 of 1.159× with wide ranges. Choose for control and deadlines. See [stepping details](backup.md#online-backup-and-stepping). |
| H7 · Autosave | Four edits per burst produced one write and verified final text. The 75% reduction follows from the workload. Replay pauses and interrupt bursts before predicting savings or loss windows. |

## Qualify a change

1. Use disposable empty, 1k, 10k and stress-scale 50k collections. Include tied times, long bodies, identifier punctuation, Unicode tags, overlapping filters, encrypted secrets and overdue Trash. Fix clock and logical input across variants. Keep keys and nonces fresh.
2. Assert matching ordered IDs, counts and excerpts against a simple reference. Capture `EXPLAIN QUERY PLAN` for the exact projections and predicates. Verify index use and unexpected sorts without asserting SQLite's entire plan string.
3. Exercise concurrent typing, saving, searching, lock, retention and backup. Delay and cancel work at transaction boundaries. Reopen after process kills, check integrity, foreign keys, FTS parity and secret markers. Process kills do not simulate power failure.
4. Record build revision, target, CPU, memory, filesystem, OS image, toolchain, SQLite version, settings, sample counts and cache state. Separate clean builds from rebuilds and diagnostic traces from timed runs. Report p50/p95/p99, completed operations, RSS, DB/WAL bytes and failures. Thirty hot samples give noisy tails. Single snapshots give no latency distribution.
5. Compare the integrated app against the linked budgets. Measure actual interactive startup, input latency, idle CPU/RAM and soak growth. A headless reopen or process RSS sample cannot establish these passes. Record untested cases explicitly.
