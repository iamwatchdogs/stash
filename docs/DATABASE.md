# Stash v1 database design

Start with [Requirements](REQUIREMENTS.md#find-the-applicable-contract) for observable behavior and [Desktop design](DESIGN.md#find-the-applicable-design) for interaction and defaults. This guide specifies how to implement persistence. It describes the intended v1 design. The [research evidence](database/evidence.md) covers a smaller headless prototype.

Use one local SQLite database. SQLite owns committed records. Rust owns validation, drafts, ranking and vault authorization. Every index, cached order and preview must be reconstructible from authorized committed data. Start locked and keep ordinary work available independently of the vault.

## Find the applicable database contract

| When working on | Read |
| --- | --- |
| Tables, constraints, IDs, timestamps, tags or indexes | [Schema](database/schema.md) |
| Worker ownership, connection settings, startup, migration, contention or shutdown | [Runtime](database/runtime.md) |
| Create, edit, duplicate, pin, count usage, autosave or retry | [Writes](database/writes.md) |
| Home ranking, filters, paging, FTS5, excerpts, cancellation or caches | [Retrieval](database/retrieval.md) |
| Credentials, encrypted payloads, unlock, revocation or sensitive diagnostics | [Vault storage](database/vault.md) |
| Trash, Undo, purge, reminders, snapshots, replacement or portability | [Data lifecycle](database/lifecycle.md) |
| Choose an optimization, reproduce a benchmark or qualify storage changes | [Evidence and verification](database/evidence.md) |

For a new implementation, establish schema and runtime first. Exercise ordinary writes through retrieval, then add the vault and lifecycle operations. For a change, follow the affected rows above through commit, invalidation and failure. Finish when the page checks and linked product scenarios pass on a disposable database.
