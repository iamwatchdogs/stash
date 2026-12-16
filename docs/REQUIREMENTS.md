# Stash — Requirements Baseline (v1)

Status: Accepted baseline (finalized from grill session).
Scope: MVP requirements for a lightweight, local-first desktop app.

## 1. Product goal

- Build a lightweight, low-resource, cross-platform desktop application.
- The app combines three capabilities in one product: notes, code snippets, and a secure secrets vault.
- The app must feel modern and intuitive, but UI/UX design details are deferred to a dedicated UI/UX session.
- The app is single-user, local-first, and offline-only in MVP.

## 2. Platform and stack

- Platforms: macOS, Windows, and Linux.
- Stack (anchored to current repo): Rust + Slint desktop app.
- Persistence: local SQLite database (WAL mode).
- No webview/Electron runtime.
- No cloud account, no sync service, no multi-user/team features in MVP.

## 3. Security and vault model

- Vault model: separate locked vault inside the app.
- Notes and snippets are always accessible.
- Secrets are visible and searchable only while the vault is unlocked.
- Unlock model: master password plus optional one-time recovery key.
- Either master password or recovery key can unlock/re-wrap the vault.
- If both master password and recovery key are lost, secrets are unrecoverable (this must be stated clearly in product behavior).

### Encryption and storage

- Use one SQLite database.
- Encrypt each secret item payload as an AEAD-encrypted blob (recommended: XChaCha20-Poly1305).
- Derive master key with Argon2id (benchmarked preset, stored KDF parameters/salt).
- Encrypt all secret payload fields, including name, notes, expiry, TOTP seed, custom field labels and values, tags, usage count, and frequency score.
- Keep only minimal plaintext plumbing for secret rows (id, type, timestamps, deleted flag).
- Decrypt secrets only in memory while vault is unlocked.

### Vault behaviors

- Auto-lock default: 15 minutes inactivity (options: 5/15/30/never).
- Manual "Lock now" action.
- Lock on app quit/restart: always.
- Lock on OS sleep: ON by default.
- Lock on minimize: OFF by default.
- Clipboard auto-clear for copied secrets: 30 seconds (clear only if clipboard still matches).
- Secret values and TOTP fields are masked by default; reveal on explicit action; per-field copy.
- Re-authentication (master password) required for: change master password, show/regenerate recovery key, and plaintext secret export.
- Re-authentication is not required for normal copy/view while unlocked.
- No secret plaintext in logs, crash reports, or default exports.

## 4. Core features

### Notes (MVP)

- Markdown-first notes.
- Fields: title, Markdown body, tags, pinned/favorite, created/updated timestamps, soft-delete state.
- Manual save by default. Optional debounced autosave, enabled in settings, with save status.
- Basic Markdown preview (toggle/split) in scope for v1.
- No folders, backlinks, attachments, or WYSIWYG in MVP.

### Code snippets (MVP)

- Single code block per snippet.
- Fields: title, language, code, description/notes, tags, pinned/favorite, created/updated timestamps, soft-delete state.
- Syntax highlighting and monospace editor.
- Actions: copy (primary), duplicate, edit, delete.
- Manual language selection in MVP.
- No multi-fragment snippet tabs/files in MVP.

### Secrets vault (MVP)

- Shared metadata includes name, tags, favorite, created/updated timestamps, and soft-delete state. Secret values use user-defined label/value rows, with masked, individually copyable single-line or multiline values.
- Optional secret notes and expiry date/time each have an independent search inclusion setting. Custom labels are searchable while unlocked; custom values are never searched.
- Password generator included.
- TOTP included: store seed securely, show current 6-digit code and countdown, allow copy.
- No attachments, password history, breach checks, browser autofill, or SSH-agent/key-file features in MVP.

### Organization and lifecycle

- Tags-only organization across all item types (multiple tags per item).
- No folders/notebooks in MVP.
- Views: All, Notes, Snippets, Secrets, Trash.
- Home defaults to frequency score, descending. The score uses usage count and the item's last-updated timestamp; see [Design](DESIGN.md#frequency-ranking). The expanded view with an empty query defaults to updated descending. Search defaults to relevance. Other available sorts include updated, created, and title.
- Item actions: pin/favorite, duplicate, soft-delete to Trash, restore, permanent delete (confirm).
- Notes/snippets: manual save by default; optional debounced autosave enabled in settings.
- Secrets: explicit Save/Cancel on create/edit (no partial autosave).
- No version history in MVP.

### Search

- Unified global search bar with keyboard shortcut (`Ctrl/Cmd+K`).
- As-you-type search (debounced).
- Scope filters: All / Notes / Snippets / Secrets; Trash is a separate view. Filters also apply to the home grid.
- Additional filters: tag and snippet language.
- Notes search fields: title, body, tags.
- Snippets search fields: title, code, description, language, tags.
- Secrets search fields (unlocked only): name, tags, custom field labels, and optional notes and expiry date/time only when individually enabled for search. Custom field values are never searched.
- Ranking: title/tag matches above body matches; relevance sort when searching, otherwise updated-desc.
- Implementation direction: SQLite FTS5 for notes/snippets; in-memory filtering over decrypted secrets while unlocked.
- Deferred until after primary MVP is functional: fuzzy/typo-tolerant search and saved searches.

### Settings panel

- General: default startup view, confirm destructive delete, simple close/quit behavior.
- Appearance: theme (System/Light/Dark), UI scale/font size, code font.
- Editor: autosave toggle (off by default) and interval, tab size, wrap toggle, Markdown preview default.
- Security/Vault: auto-lock timeout, lock-on-sleep/minimize toggles, clipboard-clear seconds, change master password, recovery-key flow (re-auth required), lock now.
- Data: show/open data directory, backup now, restore backup, export/import.
- About: version, data path, license.

### Data portability

- Backup/restore: one-click backup of SQLite DB and restore from backup (app restart as needed).
- Export notes/snippets: JSON and Markdown (selected/all).
- Export secrets: encrypted vault export by default (password/key-protected bundle).
- Plaintext secret export: only with explicit re-auth and warning.
- Import: app JSON format in MVP.
- No sync service; user-managed external sync of DB is at user risk and must be documented.

## 5. Lightweight and low-resource requirements (MVP budgets)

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

### Required implementation constraints

- Keep native Rust + Slint stack (no webview/Electron).
- Use virtualized lists for item views.
- Lazy-load note/snippet bodies (load detail on selection).
- Debounce search input (100-200 ms).
- Use SQLite WAL, prepared statements/transactions, indexes, and FTS5 for notes/snippets.
- Use bounded queries (`LIMIT`) for list/search results; do not load full bodies for list views.
- Minimize dependencies and bundled assets.
- Ship release builds with size/performance-oriented settings (`strip`, thin LTO, small/perf-tuned opt level as measured).

## 6. Modern GUI (deferred details, baseline only)

- UI/UX design and visual direction are deferred to a dedicated UI/UX session.
- Baseline requirement remains: modern, intuitive, lightweight desktop GUI.

## 7. Explicit non-goals (MVP)

- Cloud sync/accounts.
- Multi-user or team features.
- Browser extension/autofill.
- Mobile or web app.
- Attachments.
- Version history.
- Multi-fragment snippets.
- Folders/backlinks/graph.
- Plugins.
- AI features.
- Breach monitoring.

## 8. MVP acceptance criteria

- App runs natively on macOS, Windows, and Linux.
- User can create, edit, delete, restore, search, and copy notes and snippets.
- User can lock/unlock vault, create/edit secrets, generate passwords, use TOTP, copy/reveal masked fields, and rely on auto-lock/clipboard clear.
- Data persists in SQLite across restarts.
- Backup/restore and export/import flows work as specified.
- Locked vault reveals no secret content or metadata.
- No secret plaintext is written to logs or default exports.
- Resource/performance measurements meet the budgets in Section 5 on representative datasets.
