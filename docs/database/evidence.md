# Optional benchmark evidence

[Database](../DATABASE.md) · [Resource budgets](../REQUIREMENTS.md#resource-budgets) · [Release acceptance](../REQUIREMENTS.md#release-acceptance)

## What the lab established

These results describe headless revision `cc50470`. Use [verification](verification.md) for production qualification.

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
| H4 · Durability | WAL allowed writer progress in all ten probes. Rollback blocked it in all ten. NORMAL reduced median save p95 to 0.68× with weaker power-loss durability. Per-save truncation cost 2.35× median, up to 31.02×. Windows ARM64 rose from 30.56 to 552.28 ms. Keep FULL and verify [deletion limits](#vault-measurements). |
| H5 · Workers | Apparent throughput 1.376×, below parity on Windows. Median save p95 rose to 1.648×. In the M2 trial one actor mode finished 10 reads against 3,000 serial reads. Cancellation invalidates the equivalent-work claim. |
| H6 · Backup | Both modes stepped. [Latency varied by host](#backup-measurements). Choose for control and deadlines. See [stepping details](backup.md#online-backup-and-stepping). |
| H7 · Autosave | Four edits per burst produced one write and verified final text. The 75% reduction follows from the workload. Replay pauses and interrupt bursts before predicting savings or loss windows. |

## Query plans

Lab names `updated` and `deleted` correspond to production `updated_at` and `deleted_at`. Use the [production queries](indexing.md) for implementation. Acquiring the offset-5000 cursor took 144 µs median (98–265.7 µs) outside the seek timing.

| Variant | Observed plan (lab) | List p95 ratio vs baseline (median, range) | Storage overhead (`main.db`) |
| --- | --- | --- | --- |
| `baseline` | `SCAN items` + `USE TEMP B-TREE FOR ORDER BY` | `1.00×` (`1.60–5.94 ms` at 10k; up to `160.18 ms` on `macos-intel-default` at 50k) | `0 B` |
| `covering` | `SCAN items USING COVERING INDEX items_live_covering` | `0.03×` (`0.01–0.04×`) | `+249,856 B` (`+2.4%` at 10k) |
| `seek` | `SEARCH items USING COVERING INDEX items_live_covering (updated<?)` | `0.01×` (`0.00–0.01×`) | `+249,856 B` (`+2.4%` at 10k) |

## Prefix measurements

| Extra prefix postings vs baseline | Median and range |
| --- | --- |

| Database size | `+3,936,256 B` (`+39%`, `1.39×` across all cells) |
| Save p95 | `3.54×` median (`0.70–61.70×`) |
| Backup time (`n=1`) | `1.62×` median (`1.08–5.11×`) |
| Restore time (`n=1`) | `1.55×` median (`1.15–1.69×`) |
| Short-prefix FTS p95 | `0.96×` median (`0.68–1.04×`) |

## Vault measurements

Argon2id at 19 MiB, two passes and one lane. Unlock p95 was the slowest of only three samples per cell.

| Cell | Unlock p95 ms | Cell | Unlock p95 ms |
| --- | ---: | --- | ---: |
| `windows-arm64-default` | 18.56 | `linux-x64-forge` | 21.03 |
| `macos-arm64-default` | 20.88 | `linux-arm64-default` | 21.79 |
| `windows-x64-forge` | 22.43 | `linux-arm64-forge` | 23.63 |
| `linux-x64-default` | 23.78 | `windows-x64-default` | 24.93 |
| `macos-arm64-forge` | 25.51 | `macos-intel-default` | 32.90 |

These counts represent raw occurrences of a deleted ordinary marker. The secure variant combined SQLite and FTS deletion controls. Zero observed hits cannot establish forensic erasure.

| Lab variant | Journal / `secure_delete` | After delete | After checkpoint | After FTS `optimize` | After `VACUUM` | `save` p95 ratio vs. cell baseline |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `baseline` | WAL / `OFF` | 7 | 4 | 4 | 0 | 1.00× |
| `secure` | WAL / `ON` | 5 | 2 | 0 | 0 | 1.02× (0.11–14.71×) |
| `rollback` | Rollback / `OFF` | 4 | 4 | 4 | 0 | 3.21× (0.20–13.85×) |

## Backup measurements

H6 compared a 64-page yielding loop with a 100-page unyielding loop. Step size and retry policy both changed. These stress ratios compare yielding with unyielding across ten measured cells.

| Metric | Median | Range |
| --- | ---: | ---: |
| Save p95 | 0.939× | 0.665–1.124× |
| Save during backup p95 | 0.872× | 0.279–1.165× |
| Backup p95 | 1.159× | 0.410–3.607× |

Single-snapshot variant runs were noisier still. Backup ratios ranged from 0.75× to 4.61× and save p95 from 0.08× to 9.67×. Use the [stepping policy](backup.md#online-backup-and-stepping) for bounded work and cancellation.
