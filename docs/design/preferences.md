# Preferences and feedback

[Design](../DESIGN.md) · [Vault actions](../requirements/vault.md) · [Data lifecycle](../requirements/lifecycle.md)

## Options and Settings

Anchor a compact dropdown to Options. Put **Theme** and three equal icon controls on the first row. Use a monitor for System, moon for Matte Black and sun for Satin White. Give each a tooltip, accessible name and selected state. Apply changes immediately and synchronize Appearance. Split the second row equally between Help and Settings. Close on toggle, Escape, outside click or navigation.

Open Settings as a full page. Put only Back at the far left of its top toolbar. Use a narrow category column and a larger pane with one category at a time. Group related properties. Show current values and concise descriptions. Persist ordinary changes immediately. After success retain the effective value and briefly show an inline Saved status. Avoid a toast per toggle. On failure show the effective value and a retry path. Confirm **Reset to defaults** per category. Reset preferences only. Keep credential changes and data operations explicit.

The local rules below govern Settings. The [T3 Code navigation example](https://github.com/pingdotgg/t3code/blob/main/apps/web/src/components/settings/SettingsSidebarNav.tsx) is illustrative only. Ctrl/Cmd+F focuses and selects the search field above categories. Replace category navigation with live results while input is nonempty. Match category names, titles, descriptions, headings and keywords across fields. Rank strongest matches first. Include the parent category and hide unavailable controls. Highlight the active result. Up and Down wrap through results and keep the active row visible. Enter or click opens the category, scrolls to the control and briefly highlights it. Show a clear no-match state. Escape clears search and restores navigation. At narrow widths let search expand over the page.

## General

Choose Home (default) or expanded Search with input focus on startup. Offer confirmation before moving to Trash, off by default. Permanent deletion always requires confirmation. Closing the final window quits the application. Apply the [shutdown rules](../requirements/lifecycle.md#startup-and-shutdown).

## Appearance

- Theme follows System by default. Also offer Matte Black and Satin White.
- Interface scale defaults to 100%. Offer 90%, 100%, 110%, 125% and 150%. For source editors offer [JetBrains Mono](material.md#geometry-and-type) (default) or system monospace. Offer 12–20 logical px in steps of 1, default 14, before scaling. Keep rendered prose and UI type unchanged. Exclude font browsing and downloads.
- Highlight matches by default only on visible result cards in Search and Trash, including the Preview results column. Exclude detail panes, documents, editors and filter suggestions. Settings and Help use independent navigation highlights. Use a subtle theme-aware tint behind the matching text only. Preserve syntax colors, weight, dimensions and readability. Avoid glow and animation. Turning it off retains contextual excerpts.
- Enable material background and background motion by default. Disabling material gives a solid theme base. Disabling motion retains the static material. Keep Background motion inactive while material is off. Preserve its stored value. Offer Motion choices System (default) and Reduced. Either OS reduction or Reduced suppresses nonessential animation and background displacement, regardless of Background motion.
- Offer System (default), Automatic and Always visible scrollbar policies.

## Editor

Expose each preference below. Apply changes without overwriting unsaved drafts.

| Preference | Default and choices |
| --- | --- |
| Save button | Return to workspace by default. Also offer Keep editing and Start a new entry. [Shortcuts](editor.md#saving) stay fixed. |
| Autosave after first save | Off. When enabled, debounce by 1 second by default. Offer 0.5, 1, 2 and 5 seconds. |
| Markdown mode | Editor by default. Also offer Split and Preview. |
| Word wrap | On for notes and off for snippets. Configure separately. |
| Line numbers | Off for notes and on for snippets. Configure separately. |
| Tab size | 2, 4 (default) or 8 spaces. |
| Convert tabs to spaces | On by default. |

## Security

- Inactivity timeout defaults to 15 minutes. Offer 5, 15, 30 minutes and Never. **Show vault timer** defaults to on. It controls only the [perimeter indicator](material.md#vault-perimeter).
- Lock on sleep defaults to on. Lock on minimize defaults to off. Quit and restart always lock.
- Clipboard clearing defaults to 30 seconds. Offer 15, 30, 60 and 120 seconds.
- Mask opened secret values by default. Allow changing this preference and the temporary reveal duration (10, 15 or 30 seconds, default 15). Keep [forced hiding and clipboard protections](../requirements/vault.md#reveal-and-copy) active.
- Provide Lock now and Change PIN. Use the [authentication requirements](../requirements/vault.md#setup-and-unlock). Master password, recovery key and vault reset are [deferred post-v1](../FUTURES.md).

## Notifications

Allow independent control of Trash card retention indicators and native expiry reminders. Show indicators by default. Native Trash reminders default to off. Request OS permission on explicit enablement when needed. On denial show “Blocked by system settings” and a link to OS settings or platform instructions. Never repeatedly prompt on launch. Offer reminder thresholds of 1, 3 or 7 days (default 3). Offer launch (default) or while running. Apply [notification privacy and frequency limits](../requirements/lifecycle.md#reminders).

## Data

Show the data path and Open data directory. Provide Backup now, Restore backup, Import and Export. Show destination, scope, consequences and relevant warnings before irreversible actions. Automatic backups default to off. Offer daily (initial choice) or weekly execution, a directory picker and adjustable retention (five automatic snapshots by default). Apply [backup and portability rules](../requirements/lifecycle.md#backup-and-portability).

## About

Show application version, data path, license and third-party notices. Keep technical identifiers selectable for support.

## Help

Present static offline articles like modern developer documentation. Use a hierarchical category and article sidebar, a readable content column, clear article, section and subsection headings, collapsible sections and contextual links. Support tables, code blocks, keyboard references and compressed illustrations. Use native text and the shared type scale. Index article headings and text locally. Load article bodies and images on demand. Keep search available while reading. Display ranked article and section links without losing the reading position. Highlight matching terms in results and the destination passage. Clear search to remove highlights. Opening a result expands its section. Save article, query and scroll position on navigation. Back retraces Help history, then restores the prior workspace. Show alt text for missing illustrations. If an article is missing, keep navigation available with an inline explanation and Back.

Cover getting started, shortcuts, search and filters, sorting and pinning, notes and snippets, vault setup and PIN, Trash deadlines, backup and restore, external synchronization risks and common questions. Show the platform's modifier names. Include the shortcuts defined in [Workspace](workspace.md), [Editor](editor.md), [Vault](../requirements/vault.md) and Settings.

## Feedback

Stack up to three toasts at the bottom right. Consolidate repeated informational events only. Preserve a separate Undo per deletion. Queue overflow in arrival order and give actionable entries priority over informational ones. Start each timeout at first display. Never evict an available Undo. Remove invalid actions under the [restoration rules](../requirements/lifecycle.md#retention-and-restoration). Keep Undo keyboard accessible. Never show secret content.

| Event | Response |
| --- | --- |
| Copy or save and return | 2-second confirmation |
| Vault lock (manual or automatic, excluding quit) | 2-second discreet accessible notice (consolidated on repeated locks; no item names, tag names, counts or query text) |
| Restore or first successful save of a duplicate | 3-second confirmation instead of a generic save toast |
| Move to Trash | 5-second confirmation with Undo |
| Autosave | Inline status only |
| Recoverable failure | Persistent message until resolved or dismissed |
| Operation exceeding 150 ms | Local indicator in the affected area |
| Long backup, restore or import | Measured progress when available. Offer cancellation only when safe. |

Keep valid content visible during refresh. Never present an obsolete result as the current selection. Avoid a full-window loader for ordinary navigation.

## Failure recovery

Show validation and failed writes inline at the affected field or editor. Keep invalid input editable. Use a persistent, dismissible notification for recoverable background failures such as a failed scheduled backup. Dismissal never marks work complete. Block only the affected operation when safe continuation requires a decision, such as a failed restore. Allow cancellation back to known-good data. If storage integrity cannot be established and continued operation is unsafe, block further work in a fatal dialog. Offer Copy details and Quit. Never allow dismissal back into an unsafe session.

State which action failed, the known cause, what remains safe and what the user can do. Use specific recovery controls. Show an expandable **Technical details** section with Copy details. Include sanitized error code, operation, application version, platform and underlying diagnostic. Exclude private paths, credentials, keys and document contents. Apply the same redaction to logs and crash reports.

For example, when a write fails because storage is full and the draft remains available, show “Couldn’t save your note. The disk is full. Your changes are still in the editor. Free some space and try again.” Offer Retry and Return to editor. For a fatal error, report the actual recovery state and follow the shutdown rules.
