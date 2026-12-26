# Stash v1 database design

Start with [Requirements](REQUIREMENTS.md#find-the-applicable-contract) for observable behavior and [Desktop design](DESIGN.md#find-the-applicable-design) for interaction and defaults. This guide specifies how to implement persistence. It describes the intended v1 design. The [research evidence](database/evidence.md) covers a smaller headless prototype.

Use one local SQLite database. SQLite owns committed records. Rust owns validation, drafts, ranking and vault authorization. Every index, cached order and preview must be reconstructible from authorized committed data. Start locked and keep ordinary work available independently of the vault.

## Find the applicable database contract

| When working on | Read |
| --- | --- |
| Component responsibilities, trust boundaries or introducing dependencies | [Architecture](database/architecture.md) and [decisions to revisit](database/decisions.md) |
| Tables, constraints, IDs, timestamps, tags or indexes | [Schema](database/schema.md) |
| Connection settings, startup, migration, instance ownership or shutdown | [Runtime](database/runtime.md) |
| Queue pressure, cancellation, stale responses or adding a reader | [Concurrency](database/concurrency.md) |
| Failed operations, uncertain commits, retries or diagnostics | [Failure contracts](database/errors.md) |
| Create, edit, duplicate, pin, count usage, autosave or retry | [Writes](database/writes.md) |
| Query plans, projections, cursors or page boundaries | [Indexing](database/indexing.md) |
| Home Frequency, scoring examples or mixed vault ordering | [Ranking](database/ranking.md) |
| Filters, FTS5, identifier matching or excerpts | [Retrieval](database/retrieval.md) |
| Cache ownership, invalidation, memory allocation or eviction | [Caching](database/caching.md) |
| Credentials, encrypted payloads, unlock, revocation or sensitive diagnostics | [Vault storage](database/vault.md) |
| Trash, Undo, purge or reminders | [Data lifecycle](database/lifecycle.md) |
| Snapshot rotation, interrupted replacement, import or export | [Backup and portability](database/backup.md) |
| Compare alternatives, interpret H1–H7 or reproduce a benchmark | [Measured evidence](database/evidence.md) |
| Sequence implementation or review outstanding design risks | [Implementation stages](database/implementation.md) |
| Freeze a contract, test failure paths or qualify a release | [Verification priorities](database/verification.md) |

For a new implementation, establish schema and runtime first. Exercise ordinary writes through retrieval, then add the vault and lifecycle operations. For a change, follow the affected rows above through commit, invalidation and failure. Finish when the page checks and linked product scenarios pass on a disposable database.
