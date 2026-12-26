# Choices to preserve when extending v1

[Database](../DATABASE.md) · [Measured trade-offs](evidence.md) · [Deferred product scope](../FUTURES.md)

These are design defaults. The lab measured selected alternatives only. Revisit a choice with the workload or requirement in the last column and preserve the same correctness checks.

| Decision | Cost avoided | Reconsider when |
| --- | --- | --- |
| One database for all item types, separate secret table | Multiple files complicate atomic snapshots, restore and coordination. | A new isolation requirement changes the threat model. |
| Relational ordinary fields and tags | JSON-only ordinary documents weaken constraints and complicate intersection queries. | A new field has no independent query or validation needs. |
| Keep source with ordinary metadata | An extra body table adds joins and failure paths. Narrow projections already avoid full reads on indexed pages. | Large real documents measurably increase page reads or memory. |
| Explicit SQL and typed domain operations | An ORM adds mapping machinery without removing the need to inspect FTS, partial indexes and plans. | Query surface grows and the same plan and transaction control can be demonstrated. |
| One owning worker | An async runtime and large pool introduce scheduling, cancellation and lock coordination. | Fair completed-work traces show foreground stalls after bounded work and cancellation. |
| Rank at a fixed instant, derive previews on demand | Persisted frequency decays out of date. Persisted rendering adds invalidation and data duplication. | Optimize computation within the same product semantics if profiling identifies a bottleneck. |
| Standard FTS5 prefix matching and full deterministic ordering | Extra postings amplify writes. Bounded ranking complicates ties and paging. | Representative queries, multiple pages and mixed types show a reproducible gain with identical output. |
| Bounded memory, default page cache and mmap off | Mapping and duplicate cache layers consume application headroom. | Idle and soak measurements show enough headroom and a meaningful latency gain. |
| WAL FULL with automatic checkpoints | NORMAL weakens durability. Per-save truncation adds foreground stalls. | Change checkpoint scheduling on demonstrated WAL growth. A durability change requires an explicit product decision. |
| Targeted integrity checks and maintenance | Full checks on every launch or VACUUM after each delete scale with file size and can block work. | Suspected corruption, migration, restore validation or measured fragmentation warrants maintenance. |
| LLVM for releases | Forge availability and performance vary by target. | Official stable coverage and paired trials support a change. |

## Hard boundaries

Keep secret metadata out of persistent ordinary indexes and never search secret values. Only explicit Save commits secret drafts. End background work at exit. These follow the [vault](../requirements/vault.md), [draft](../requirements/items.md#drafts-and-commits) and [lifecycle](../requirements/lifecycle.md) contracts. A faster benchmark cannot waive them.
