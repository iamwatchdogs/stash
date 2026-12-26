# Qualification and remaining experiments

[Database](../DATABASE.md) · [Lab evidence](evidence.md) · [Release scenarios](../REQUIREMENTS.md#release-acceptance)

These are proposed validation priorities. P0 resolves storage and privacy contracts before freezing them. P1 informs optimization and release readiness. Product acceptance requirements apply regardless of priority.

## P0 · Before freezing the contracts

| Workload | Required observation |
| --- | --- |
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

## Evidence to retain

Use the [measurement procedure](evidence.md#qualify-a-change). Record the fixture, clock, expected outcome, observed result, revision, runner, command, sample counts and redacted trace location for each case. Include failures, cancellations and unsupported combinations. Distinguish measured passes, failures and untested cases. Never average away a wrong result, a leaked marker, an invalid snapshot or a platform exceeding a hard limit.
