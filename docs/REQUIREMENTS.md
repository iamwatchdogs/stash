# Stash v1 requirements

Stash helps one person capture, find, inspect and copy notes, code snippets and secrets. Operation is offline-only on macOS, Windows and Linux. Make no network requests, including for Help, fonts, rendering or diagnostics. Use native Rust and Slint with one local SQLite database in WAL mode. Keep notes and snippets accessible independently of the vault. Start with the vault locked.

## Find the applicable contract

| When working on | Read |
| --- | --- |
| Item fields, validation, drafts, duplication, saving or autosave | [Items and writes](requirements/items.md) |
| Matching, excerpts, filter combinations, pinning, sort order or usage scores | [Retrieval](requirements/retrieval.md) |
| Vault setup, PIN, encryption, locking, reveal or clipboard | [Vault](requirements/vault.md) |
| Deferred post-v1 features | [Deferred features](FUTURES.md) |
| Deletion, reminders, backups, import, export or shutdown | [Data lifecycle](requirements/lifecycle.md) |
| Screen states, navigation, controls, visual behavior or user preferences | [Desktop design](DESIGN.md) |
| SQLite schema, queries, persistence, vault storage, migrations, recovery or database performance | [Database design](DATABASE.md) |
| Release qualification | [Resource budgets](#resource-budgets) and [acceptance scenarios](#release-acceptance) |

These pages define the v1 implementation baseline. See [implementation choices](requirements/choices.md) for decisions that fill gaps in the interview. Requirements define data and behavior. Design defines their presentation, interaction and configurable defaults. Apply the vault rules to every view, including Trash, Help, suggestions and diagnostics.

## Scope limits

Use tags for organization and single-item selection for operations. Empty Trash and whole-collection export are explicit collection actions. Exclude folders, notebooks, backlinks, graphs, attachments, version history, rich-text editing and multi-file snippets. Exclude custom date ranges, advanced query builders, saved filter presets, saved searches, fuzzy search and typo correction.

Use local credentials (a 4-digit PIN in v1; master password and recovery key are [deferred](FUTURES.md)). Exclude accounts, synchronization, teams, external services, browser integration, autofill, password history, breach monitoring, biometrics, SSH agents and key-file management. Exclude mobile and web clients, webviews, Electron, AI features, plugins, external font extensions, custom key mappings, tray operation and background services.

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

Use prepared statements, transactions and indexes. Virtualize collections and bound each page with `LIMIT`. Load full bodies on demand. Keep storage, rendering and indexing work off the input path. Minimize dependencies and bundled assets. Ship stripped release builds with thin LTO. Measure those builds and select optimization levels by measured size and latency.

## Release acceptance

Run each scenario on all three platforms. Record the build, hardware, dataset, renderer and observed result. Report target misses separately. A result beyond a maximum fails the budget.

Use disposable local databases and synthetic credentials. Run the following suites with network access disabled. Record each case separately. Exercise both pointer and keyboard paths where applicable.

| Suite | Coverage |
| --- | --- |
| [Workspace](requirements/acceptance/workspace.md) | Home, Search, ordinary retrieval, cards, Preview and navigation |
| [Editing](requirements/acceptance/editing.md) | Validation, single-draft type-switch guard, metadata, rendering and write failures |
| [Security](requirements/acceptance/security.md) | Secret fields, PIN setup/change, clipboard ownership, lock boundaries and storage |
| [Lifecycle](requirements/acceptance/lifecycle.md) | Trash retrieval, retention, Undo, reminders, data transfer and exit |
| [Presentation](requirements/acceptance/visual.md) | Settings, Help, accessibility, feedback, motion, fallback rendering and resource budgets |
