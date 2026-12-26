# Implementation order

[Database](../DATABASE.md) · [Architecture](architecture.md) · [Qualification and open experiments](verification.md)

For a new implementation work down the table. For an existing feature start at the first affected boundary and rerun downstream cases that depend on it. Each row ends with observable evidence. The lab is a comparison fixture, never proof that the app passes.

| Stage | Deliverable | Exit criterion |
| --- | --- | --- |
| 1. Domain | [Validated items](../requirements/items.md), typed identity, time and authorization | Fixed-clock tests cover missing titles, duplicate tags, repeated secret labels, edit versus use, and deletion deadlines. |
| 2. Foundation | [Schema](schema.md), [runtime and migrations](runtime.md) | Empty creation, reopen, every migration, interrupted upgrade, newer-file refusal and a competing process preserve the expected collection. |
| 3. Ordinary records | [Transactional writes](writes.md) and tag associations | Create, duplicate, edit and pin survive reopen. Injected failures leave no partial record or orphan link. |
| 4. Retrieval | [Indexes](indexing.md), [Home ranking](ranking.md) and paged projections | Reference order and selection survive ties, reversal, refresh, pinning and filters. Ranking performs zero writes. |
| 5. Search | [FTS maintenance and tokenizer](retrieval.md#search) | Search and rebuild agree on IDs, order and excerpts. Hostile input is data. Delayed old responses cannot replace the current view. |
| 6. Editor | Draft generations, [autosave and retry](writes.md) | The [editing suite](../requirements/acceptance/editing.md) covers explicit creation, failed navigation, edits during save and exact reversion. |
| 7. Vault | [Credentials, payloads and session revocation](vault.md) | [Security scenarios](../requirements/acceptance/security.md) pass. Retest mixed ranking, tags and stale delivery across lock and re-unlock. |
| 8. Trash | [Retention, Undo and reminders](lifecycle.md) | Locked cleanup and exact-deadline restore tests pass. Filtering never narrows confirmed Empty Trash. |
| 9. Portability | [Snapshots, replacement and JSON import](backup.md) | A WAL-only commit survives backup. Staging failures preserve the old collection. No secret enters ordinary export. |
| 10. Resilience | [Fault injection](verification.md) and [error outcomes](errors.md) | Repeat every interrupted transition across reopen. Verify integrity, authorization, search parity and committed counts after each run. |
| 11. Integration | Desktop using release settings | Record [budget results](../REQUIREMENTS.md#resource-budgets) and [release scenarios](../REQUIREMENTS.md#release-acceptance) per platform. Identify unmeasured cases and regressions explicitly. |

## Independent assessment

The original design review returned **WARN** from all three perspectives. The database mechanisms are viable. These findings limit which contracts can be called validated.

- **Data modeling.** Fixture IDs and flat tags do not exercise production identity, relational tags, reminder state, versioned credentials or the full Home query. Prove those with the real migrations and populated schema.
- **Lifecycle and privacy.** Exercise authorization at commit and delivery, the locked retention boundary and exclusive replacement. A successful process-kill test cannot establish hardware power-loss behavior.
- **Performance.** Exclude cancelled reads from completed throughput. Test caches under edits, compare ranking against an exact reference and separate cursor acquisition from page traversal. Test realistic typing before estimating savings.

Keep each finding open until its [verification case](verification.md) has reproducible evidence. Change the implementation decision only when correctness and the affected resource budgets still hold.
