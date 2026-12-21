# Preferences and feedback

[Design](../DESIGN.md) · [Vault actions](../requirements/vault.md) · [Data lifecycle](../requirements/lifecycle.md)

## Options and Settings

Anchor a compact dropdown to Options. Put **Theme** and three equal icon controls on the first row. Use a monitor for System, moon for Matte Black and sun for Satin White. Give each a tooltip, accessible name and selected state. Apply changes immediately and synchronize Appearance. Split the second row equally between Help and Settings. Close on toggle, Escape, outside click or navigation.

Open Settings as a full page. Put only Back at the far left of its top toolbar. Use a narrow category column and a larger pane with one category at a time. Group related properties. Show current values and concise descriptions. Persist ordinary changes immediately. On failure show the effective value and a retry path. Confirm **Reset to defaults** per category. Reset preferences only. Keep credential changes, recovery and data operations explicit.

Follow the [T3 Code settings navigation pattern](https://github.com/pingdotgg/t3code/blob/main/apps/web/src/components/settings/SettingsSidebarNav.tsx). Ctrl/Cmd+F focuses and selects the search field above categories. Replace category navigation with live results while input is nonempty. Match titles, descriptions, headings and keywords across fields. Rank strongest matches first. Include the parent category and hide unavailable controls. Highlight the active result. Up and Down wrap through results and keep the active row visible. Enter or click opens the category, scrolls to the control and briefly highlights it. Show a clear no-match state. Escape clears search and restores navigation. At narrow widths let search expand over the page.

## General

Choose Home (default) or expanded Search with input focus on startup. Offer confirmation before moving to Trash, off by default. Permanent deletion always requires confirmation. Closing the final window quits the application. Apply the [shutdown rules](../requirements/lifecycle.md#startup-and-shutdown).

## Appearance

- Theme follows System by default. Also offer Matte Black and Satin White.
- Interface scale defaults to 100%. Offer 90%, 100%, 110%, 125% and 150%. Allow editor font size changes and limit font choices to the [approved families and native defaults](material.md#geometry-and-type).
- Highlight search matches by default. Use a subtle theme-aware tint behind the matching text only. Preserve syntax colors, weight, dimensions and readability. Avoid glow and animation. Turning it off retains contextual excerpts.
- Enable material background and background motion by default. Disabling material gives a solid theme base. Disabling motion retains the static material. Respect OS reduced motion by default and allow further reduction.
- Offer System (default), Automatic and Always visible scrollbar policies.

## Editor

Expose each preference below. Apply changes without overwriting unsaved drafts.

| Preference | Default and choices |
| --- | --- |
| Save button | Return to workspace by default. Also offer Keep editing and Start a new entry. [Shortcuts](editor.md#saving) stay fixed. |
| Autosave after first save | Off. When enabled, debounce by 1 second by default. Allow interval changes. |
| Markdown mode | Editor by default. Also offer Split and Preview. |
| Word wrap | On for notes and off for snippets. Configure separately. |
| Line numbers | Off for notes and on for snippets. Configure separately. |
| Tab size | 4 spaces by default. |
| Convert tabs to spaces | On by default. |

## Security

- Inactivity timeout defaults to 15 minutes. Offer 5, 15, 30 minutes and Never. **Show vault timer** defaults to on. It controls only the [perimeter indicator](material.md#vault-perimeter).
- Lock on sleep defaults to on. Lock on minimize defaults to off. Quit and restart always lock.
- Clipboard clearing defaults to 30 seconds. Offer 15, 30, 60 and 120 seconds.
- Mask opened secret values by default. Allow changing this preference and the temporary reveal duration (15 seconds by default). Keep [forced hiding and clipboard protections](../requirements/vault.md#reveal-and-copy) active.
- Provide Lock now, Change master password, Show recovery key and Regenerate recovery key. Use the [authentication requirements](../requirements/vault.md#setup-and-recovery).

## Notifications

Allow independent control of Trash card retention indicators and native expiry reminders. Show indicators by default. Offer reminder thresholds of 1, 3 or 7 days (default 3). Offer launch (default) or while running. Apply [notification privacy and frequency limits](../requirements/lifecycle.md#reminders).

## Data

Show the data path and Open data directory. Provide Backup now, Restore backup, Import and Export. Show destination, scope, consequences and relevant warnings before irreversible actions. Automatic backups default to off. Offer daily or weekly execution, a directory picker and adjustable retention (five automatic snapshots by default). Apply [backup and portability rules](../requirements/lifecycle.md#backup-and-portability).

## About

Show application version, data path, license and third-party notices. Keep technical identifiers selectable for support.

## Help

Provide a searchable offline documentation reader with category navigation, clear headings, collapsible sections and contextual links. Support tables, code blocks, keyboard references and compressed illustrations. Use native text and the shared type scale. Index article headings and text locally. Load article bodies and images on demand. Search results navigate to the relevant section. Back restores the previous workspace.

Cover getting started, shortcuts, search and filters, sorting and pinning, notes and snippets, vault setup and recovery, Trash deadlines, backup and restore, external synchronization risks and common questions. Show the platform's modifier names. Include the shortcuts defined in [Workspace](workspace.md), [Editor](editor.md), [Vault](../requirements/vault.md) and Settings.

## Feedback

Stack up to three toasts at the bottom right. Consolidate repeated events. Keep Undo keyboard accessible. Never show secret content.

| Event | Response |
| --- | --- |
| Copy or save and return | 2-second confirmation |
| Restore or duplicate | 3-second confirmation |
| Move to Trash | 5-second confirmation with Undo |
| Autosave | Inline status only |
| Recoverable failure | Persistent message until resolved or dismissed |
| Operation exceeding 150 ms | Local indicator in the affected area |
| Long backup, restore or import | Measured progress when available. Offer cancellation only when safe. |

Keep valid content visible during refresh. Never present an obsolete result as the current selection. Avoid a full-window loader for ordinary navigation.

## Failure recovery

State which action failed, the known cause, what remains safe and what the user can do. Use specific recovery controls. Show an expandable **Technical details** section with Copy details. Include sanitized error code, operation, application version, platform and underlying diagnostic. Exclude private paths, credentials, keys and document contents. Apply the same redaction to logs and crash reports.

For example, when a write fails because storage is full and the draft remains available, show “Couldn’t save your note. The disk is full. Your changes are still in the editor. Free some space and try again.” Offer Retry and Return to editor. For a fatal error, report the actual recovery state and follow the shutdown rules.
