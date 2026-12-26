# Storage architecture

[Database](../DATABASE.md) · [Product scope](../REQUIREMENTS.md#scope-limits)

Use a single local database, a blocking SQLite worker and a separate vault authorization boundary. Spend complexity on preventing stale writes, unwanted disclosure and unrecoverable replacement. The [baseline](evidence.md) already had substantial headroom for the measured 10k queries. Its timestamp page says little about Home Frequency, and a fast lookup cannot compensate for delivering a private result after lock.

## Ownership and data flow

```text
Application state (workspace, selection, draft)
        │ typed intent + current generations
        ▼
Domain operations ───────► Vault session (keys, authorization, private search)
        │                         │ sealed bytes or revocation
        ▼                         ▼
Bounded command queue ──► Database worker ──► One local SQLite database
                                │                ├ ordinary rows, tags, FTS5
                                │                ├ credentials, encrypted rows
                                │                └ preferences, maintenance
                                ▼
                 Committed changes or scoped read results
                                │
                   Validate generations before display
```

Use these as Rust module boundaries. A worker owns its connection. A module boundary alone does not require another thread, crate or service.

| Owner | Inputs and outputs | Invariant |
| --- | --- | --- |
| Application | Captures view, pending destination, selection and draft. Consumes typed outcomes. | A later edit remains dirty when an earlier save completes. |
| Domain | Validates fields, access, time and legal transitions. Builds commands from intent. | Entry points such as shortcuts, editor, card and import use the same rules. |
| Storage | Owns bound SQL, transaction scope, revisions and schema changes. | A success receipt identifies the durable version. A projection can be reconstructed after failure. |
| Search | Tokenizes eligible fields, merges authorized candidates, orders IDs and builds excerpts. | Each result belongs to a single request, collection and authorization state. |
| Vault | Owns keys, credentials, sensitive buffers and session revocation. | Ordinary operations work while locked. Only authorized code sees decrypted fields. |
| Maintenance | Schedules cleanup and snapshots and coordinates exclusive replacement. | Work ends with the app. Maintenance respects foreground latency and never races replacement. |

### Trace a change

For a pin action, carry identity and expected revision through validation and queue admission. Commit the pin, timestamp and revision together. For a secret, authorize against the current session and seal the updated payload. Only after commit update ranking metadata, invalidate affected pages and reapply the current view. If navigation already changed, reconcile committed state without reopening the old detail. If replacement intervened, discard the old database's response entirely.

For a read, capture the authorized scope before fetching candidates. Merge only accessible results. Recheck scope when handing off to the application. A lock between computation and delivery invalidates even tag suggestions and counts. A failed read leaves the last safe view available.

## Technology and scope

Use bundled, pinned SQLite with FTS5 through `rusqlite`, explicit SQL and typed Rust operations. Keep release measurements on stripped thin-LTO builds using the project's standard LLVM toolchain. Run offline across Windows, Linux and macOS. The public lab is supporting evidence, never a runtime dependency.

Before adding a storage feature, identify its durable source, transaction owner, authorized readers, invalidation event and restart behavior. Test one success and one interrupted transition. If a proposed cache or index cannot be rebuilt from authorized committed records, treat it as new durable state and specify migration and recovery first.
