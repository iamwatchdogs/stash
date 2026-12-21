# Stash v1 requirements

Stash helps one person capture, find, inspect and copy notes, code snippets and secrets. All core functions work offline on macOS, Windows and Linux. Use native Rust and Slint with one local SQLite database in WAL mode. Keep notes and snippets accessible independently of the vault. Start with the vault locked.

## Find the applicable contract

| When working on | Read |
| --- | --- |
| Item fields, validation, drafts, duplication, saving or autosave | [Items and writes](requirements/items.md) |
| Matching, excerpts, filter combinations, pinning, sort order or usage scores | [Retrieval](requirements/retrieval.md) |
| Vault setup, encryption, recovery, locking, reveal or clipboard | [Vault](requirements/vault.md) |
| Deletion, reminders, backups, import, export or shutdown | [Data lifecycle](requirements/lifecycle.md) |
| Screen states, navigation, controls, visual behavior or user preferences | [Desktop design](DESIGN.md) |
| Release qualification | [Resource budgets](#resource-budgets) and [acceptance scenarios](#release-acceptance) |

These pages form the approved v1 specification. Requirements define data and behavior. Design defines their presentation, interaction and configurable defaults. Apply the vault rules to every view, including Trash, Help, suggestions and diagnostics.

## Scope limits

Use tags for organization and single-item selection for operations. Empty Trash and whole-collection export are explicit collection actions. Exclude folders, notebooks, backlinks, graphs, attachments, version history, rich-text editing and multi-file snippets. Exclude saved searches and typo correction.

Use local credentials. Exclude accounts, synchronization, teams, external services, browser integration, autofill, password history, breach monitoring, biometrics, SSH agents and key-file management. Exclude mobile and web clients, webviews, Electron, AI features, plugins, external font extensions, custom key mappings, tray operation and background services.

## Resource budgets

These are testable targets on supported OSes (macOS/Windows/Linux), measured on representative datasets (0 / 1k / 10k items).

| Metric | MVP target | Max acceptable |
| --- | ---: | ---: |
| Idle RAM (RSS), 60s idle | 60-120 MB | 180 MB |
| Idle CPU, 30s average (no input/sync/animation) | ~0% (<=0.3%) | 1% sustained |
| Cold start to interactive UI | < 500 ms good / < 1.0 s p95 | 1.5 s |
| Warm start | < 250 ms | 500 ms |
| Release binary size (stripped) | 5-15 MB | 25 MB |
| Installer/package size (per OS) | 6-25 MB | 35 MB |
| List/filter 10k items | < 50 ms | 150 ms |
| Open item | < 20 ms | 150 ms |
| Full-text search 10k items (p95) | < 100 ms | 150 ms |
| UI response / typing-scroll | < 16 ms typical (no visible jank) | no frame > 100 ms |
| 30-min soak memory growth | < 10 MB | 25 MB |

Use prepared statements, transactions and indexes. Virtualize collections and bound each page with `LIMIT`. Load full bodies on demand. Keep storage, rendering and indexing work off the input path. Minimize dependencies and bundled assets. Measure stripped release builds with thin LTO and select optimization levels by measured size and latency.

## Release acceptance

Run each scenario on all three platforms. Record the build, hardware, dataset, renderer and observed result. Report target misses separately. A result beyond a maximum fails the budget.

1. Launch offline with empty and populated databases. Create each type, restart and verify saved contents. Confirm that locked secrets are absent. Exercise [navigation](design/workspace.md) by keyboard and pointer.
2. Verify manual save, both save shortcuts, first save with autosave enabled, an interrupted write and a retry. Check that an unsaved edit never replaces the saved card.
3. Run the [retrieval examples](requirements/retrieval.md#verification) with mixed item types. Repeat in Trash. Lock during an outstanding search and verify that late results cannot restore hidden data.
4. Exercise recovery, lock triggers, automatic masking and clipboard replacement. Inspect the database, search index, diagnostics and ordinary exports for test secret plaintext.
5. Delete, undo, restore, expire and empty Trash. Test a deadline during shutdown. Restore a snapshot, import app JSON and check all export formats.
6. Verify every [visual acceptance condition](design/material.md#visual-acceptance), including scaling, reduced motion and idle rendering. Exercise [settings and failure recovery](design/preferences.md) with the keyboard and a screen reader.
