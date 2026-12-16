# Stash desktop design

Status: UX specification for the MVP. The wireframes define the layout and interaction states. This document defines the behavior between them. [Requirements](REQUIREMENTS.md) defines product scope, security, and performance constraints. Where the original baseline differed, it has been updated for this design.

## 1. Purpose and scope

Stash is a local-first desktop app for notes, code snippets, and secrets. Its main task is to help one user find, inspect, copy, create, and edit an item quickly. The app runs offline on macOS, Windows, and Linux. Use the native Rust and Slint stack.

This document specifies the desktop experience, not a pixel-perfect visual design. The supplied images are schematic. Their labels explain the controls; they are not interface copy. Preserve the layout and behavior described here when polishing the UI.

| Reference | State | Layout |
| --- | --- | --- |
| [main-page-1.png](assets/main-page-1.png) | Home | Centered title, tagline, and search; controls above a card grid. |
| [main-page-2.png](assets/main-page-2.png) | Search | Search and utility controls at the top; a large results grid below. |
| [main-page-3.png](assets/main-page-3.png) | Preview | Top search bar; narrow results column on the left and selected item on the right. |

The full-page item view, creation page, settings, and vault flows extend these references. They must use the same visual language.

## 2. Terms and visual direction

- **Item**: a note, snippet, or secret.
- **Card**: a compact representation of an item in a grid or results column.
- **Home**: the default view with the centered search and frequently used items.
- **Search view**: the expanded search and results grid, including when the query is empty.
- **Preview**: the selected item's read-only panel beside the results.
- **Item view**: the full-page view of an item, reached by opening it.
- **Creation page**: the full-page page for a new item, with a type selector.
- **Vault**: the separately locked area that protects secrets.

Use a restrained, modern desktop style. Let content and spacing establish hierarchy. Use one consistent accent, a coherent neutral palette, a small radius scale, and recognizable icons. Support System, Light, and Dark themes. The dark wireframes establish structure, not a mandatory dark-only palette. Maintain visible focus, readable contrast, and a consistent treatment for selected, hovered, disabled, and destructive controls. Do not use decorative motion or make the app resemble a web dashboard.

At the reference width, home and search show a multi-column card grid, approximately four columns. The preview uses a single-column result list and a larger detail panel. Adapt column count to available width and UI scale. Keep controls usable and prevent horizontal clipping. At narrow widths, prioritize the preview and provide access to the result list without losing selection or search state. Scroll the results and the detail content independently when both are visible.

## 3. Main states and navigation

| Current state | Action | Result |
| --- | --- | --- |
| Home | Focus search or press Ctrl/Cmd+K | Search view; move focus and retain any current filters. |
| Home or search | Single-click an item card | Preview that item in the split view. |
| Home, search, or preview | Double-click an item card | Open that item in the full-page item view. |
| Search | Clear the query while search remains focused | Stay in search view; show accessible items in updated order. |
| Search | Query is empty and search loses focus | Return to home, except while interacting with the results or their controls. |
| Preview | Close preview | Return to search view with the query, filters, sort, and scroll position preserved. |
| Item view | Back | Return to the originating search results, including query, filters, sort, and scroll position. |
| Home or search grid | Activate the first, translucent plus card | Open the creation page. |
| Creation page | Save or cancel and leave | Return to the originating view and refresh its items. |

Search is an active workspace, not just a focused text field. Clicking a result, filter, sort control, or preview must not collapse it merely because the text field lost focus. Return home only when the query is empty and the user leaves the search workspace, such as by clicking unused background or pressing Escape after closing any preview. A nonempty query stays in search view when the field loses focus. A click on a card from home enters preview directly. The prior home state is represented as an empty-query search workspace when preview closes or the item view goes back.

In the search and preview states, keep the search bar across the top and theme and settings controls at the upper right. Hide the home title and tagline. Do not clear the query when changing selection, opening a result, or closing its preview. Escape closes a transient menu first, then the preview; in search with an empty query it returns home. Provide a visible close control for preview and a visible Back control in the item view.

## 4. Home and cards

Show the app name and a short tagline centered above the search field. Place theme and settings controls at the upper right. Put Filter and Sort above the card area, aligned to its right as in the wireframe. The first card is a translucent, clearly labeled **Create item** card with a plus icon. It remains first regardless of sorting. It is an action, not a search result or an item. It does not appear in the preview's result column.

The remaining home cards represent accessible, non-deleted items, ordered by frequency score by default. A card shows its title, item type, relevant tags, and a compact, safe summary where available. A snippet may show its language. Never show secret values on a card. While locked, do not show secret cards or their metadata. Use a clear selected treatment without relying on color alone. A card's click target must not conflict with its own action controls.

When there are no items, retain the creation card and show brief guidance. If filters hide all items, explain that no items match and offer a clear-filters action. Trash is not mixed into normal cards.

### Frequency ranking

The home default ranks accessible items by a decaying frequency score. Store the usage count, last-updated timestamp, and current score with each item. Count each successful explicit copy of item content or an individual secret value as one use. Opening an item in the full-page view is also one use; selecting or closing its preview is not. Do not count failed copies, passive rendering, search, or autosave as use. Editing updates the item's last-updated timestamp; it does not increment usage count by itself.

Use usage count and the age of last update as the score inputs. A suitable deterministic model is `log1p(usage_count) + update_weight * exp(-ln(2) * update_age / update_half_life)`. Clamp negative ages caused by clock changes to zero. Use named, documented application constants for the weight and half-life; tune them from observed behavior, not as user settings in MVP. Recompute the effective score when ranking and persist the refreshed score; an old persisted score must not freeze the decay. Use updated time descending, then a stable item identifier, to break equal scores. Score changes must not change the item's last-updated timestamp or cause the item to reorder unexpectedly while the user is interacting with it; refresh ordering on the next explicit refresh or return to the view.

The use count is cumulative; this model decays the recency contribution from edits, not historical use count. Opening or copying an old item raises its count but does not change its last-updated timestamp. Keep secret counts, scores, and any associated metadata encrypted in the secret payload. Calculate their ranks only while unlocked; locking removes secret ranks and cards from memory and display. Do not add plaintext secret usage metadata to the database.

## 5. Search, filter, and sort

Focus expands the centered home search to the top of the search view. An empty query shows accessible items sorted by last update descending. Entering a query performs debounced, as-you-type search and defaults to relevance. Search remains usable with keyboard and pointer. Ctrl/Cmd+K focuses it from the main workspace. Give the field an accessible name, a clear action, and a visible focus indicator.

Search note title, body, and tags; snippet title, code, description, language, and tags. Search unlocked secret name, tags, and custom field labels. Search a secret's optional notes or expiry date/time only if that field's own search checkbox is enabled. Do not search custom values, password values, or TOTP seeds. Search secrets in memory only while unlocked. A locked vault contributes no secret names, labels, counts, or matches. If the vault is locked, an unobtrusive status may explain that secrets are excluded without revealing whether any exist.

Rank title/name and tag matches above body or other eligible field matches. Use the same relevance semantics across item types, with deterministic ties resolved by last update descending and then stable identifier. An explicit user sort overrides relevance until the query changes or the user selects another sort. Fuzzy or typo-tolerant matching is outside MVP; “closest match” means relevance among actual matches, not guaranteed typo correction. Show a no-results message with actions to change the query or clear filters. Do not present an empty query as a failed search.

**Filter** opens a compact menu for item scope: All, Notes, Snippets, or Secrets. It also supports tag and snippet-language filters. Filters combine with the query and each other; show active filters and allow individual removal or clearing all. A language filter applies to snippets, so non-snippets are excluded while it is active. Selecting Secrets while locked offers unlock without revealing secret metadata. Trash is a separate view reached through application navigation; it is not part of All.

**Sort** offers Frequency, Updated, Created, and Title; offer Relevance when a query is nonempty. Frequency, Updated, and Created default to descending; Title defaults to ascending. Make the selected sort and direction visible and let the user reverse direction. Default to Frequency on home, Updated for an empty-query search, and Relevance for a nonempty query. A filter change preserves the selected sort. When a query becomes nonempty or empty, apply the corresponding default; the user may override it afterward. Sort applies after filtering, and the create card stays first in a grid.

## 6. Preview and full-page item view

Selecting a result changes the grid into the wireframe's split layout. The left column contains Filter, Sort, and a vertically scrollable list of cards. The right panel shows the selected title, applicable description, tags, content, and actions. The selection remains visible and identifiable. Selecting another card replaces the preview; it does not navigate away. Provide Pin/Unpin, Edit, Delete, and Close controls. A tag's remove control belongs only in an editable context: previewing an item must not silently remove tags.

For a note, show readable Markdown content and a copy action. For a snippet, show its language and syntax-highlighted code in a monospace content area, with Copy. For a secret, show the metadata and labeled fields only while unlocked. Mask each secret value by default and provide explicit reveal and per-field copy actions. Show enabled notes and expiry details as applicable. Support the existing password generator and TOTP requirements without treating TOTP seeds as ordinary searchable text. Copies of secret values follow the vault clipboard-clear rule.

Double-click opens the item view across the available page. It has a Back control and the same content and applicable actions as preview, with more space for reading or editing. It is a distinct navigation state, not an enlarged preview overlay. Back restores the previous search context. If an item is removed or no longer matches while open, refresh results on return and do not restore a stale selection. If the vault locks while a secret is visible, immediately remove its content, reveal state, and secret selection; return to safe results with a locked notice.

Delete moves an item to Trash. Trash offers Restore and permanent deletion; confirm permanent deletion. Respect the destructive-delete confirmation setting. Pin/favorite, duplicate, copy, edit, and delete must be available as appropriate to the item type. Confirm success or show a specific recoverable error without displaying secret content in notifications.

## 7. Creation and editing

The creation page occupies the full content area and has a visible Back/Cancel action and a simple Note / Snippet / Secret selector. All types share a consistent metadata section: title/name, tags, favorite state, and optional description where applicable. Created and updated timestamps are system-managed. The selector preserves a separate draft for each type while the page stays open. It does not convert the content of one type into another.

Notes and snippets use the same editor layout. A note uses Markdown as its only language and shows an immediate, debounced rendered preview. A snippet uses a manually selected language, a monospace code editor, syntax highlighting, and one code block. Provide description/notes for a snippet. Both support the configured tab size and wrapping. Note rendering must treat user-provided Markdown as untrusted content.

For a secret, use a form instead of the code editor. Require an unlocked vault before accepting secret input. If locked, offer unlock or first-time vault setup; cancellation returns to the previous safe state and preserves non-secret drafts. The user adds, edits, and removes label/value rows. Each row has a label, a masked value, a reveal control, and a copy action. Offer single-line and expandable multiline value controls. The approximately 128-character single-line field describes its intended size, not silent truncation; use the multiline control for longer content. Preserve entered values when changing the control type. Validate labels and values without exposing their contents in errors.

Offer optional secret notes and expiry date/time. Each has its own clearly labeled **Include in search** checkbox, off by default. Search inclusion applies only while the vault is unlocked. Secret values remain excluded even when either checkbox is enabled. Provide password generation and an optional TOTP setup as explicit secret-form capabilities. Mask passwords, custom values, and TOTP seeds by default.

Manual Save is the default for notes and snippets. A settings toggle enables debounced autosave for those types, with visible saving, saved, and error states. Secrets always use explicit Save and Cancel, with no partial autosave. A manual save must validate required fields and show errors next to them. Successful save creates or updates the selected item; failure preserves the draft and offers retry.

Switching types keeps each draft independently. On Back, Cancel, window close, or another navigation that would discard any unsaved draft, ask the user to save, discard, or stay. Only offer Save when the draft can actually be saved; validation errors keep the page open. Autosaved changes do not trigger a discard warning once saved. Unsaved secret drafts exist only in memory. If the vault locks, immediately clear their plaintext and inform the user that the unsaved secret draft was discarded; do not defer locking for a confirmation. Previously saved secrets remain encrypted.

## 8. Vault, settings, and lifecycle

The vault starts locked after launch and locks on quit, restart, and OS sleep by default. Its default inactivity timeout is 15 minutes; offer 5, 15, 30 minutes, and never. Lock on minimize is off by default. Provide an accessible Lock now action and an unlock flow using the master password or recovery key. First-time setup must explain recovery-key storage and that loss of both credentials makes secrets unrecoverable. Re-authenticate for changing the master password, showing or regenerating the recovery key, and plaintext secret export. Do not require re-authentication for ordinary view or copy while unlocked.

Secret clipboard copies clear after 30 seconds by default, only if the clipboard still contains the copied value. Do not put plaintext secrets in logs, crash reports, search indexes, or default exports. Never show a secret's metadata, label, frequency, preview, or result count while locked. Search and preview state must be invalidated promptly when the vault locks.

The settings control opens settings with a clear path back to the prior workspace. Include General, Appearance, Editor, Security/Vault, Data, and About as defined in the requirements. Theme control gives direct access to the same System/Light/Dark preference as settings; keep both in sync. Settings changes should show their current value and save or error feedback. Backup, restore, import, export, recovery, and irreversible deletion must clearly state their effect and ask for confirmation where the requirements require it.

## 9. Accessibility, feedback, and performance

Every action must have an accessible name, including icon-only theme, settings, reveal, copy, close, and plus controls. Keyboard users can reach search, filters, sort, cards, preview actions, editors, and navigation in a logical order. Provide visible focus and equivalent keyboard operations: Enter opens the focused card, and a separate accessible selection action opens its preview. Restore focus to the originating card or a sensible adjacent control after closing a panel or returning. Announce results, errors, save state, and vault lock without announcing secret values. Respect system text scaling, high contrast, and reduced-motion preferences.

Use subtle, brief transitions only to clarify the layout change. Preserve input focus when search moves to the top. Search, selection, scrolling, and typing must remain responsive. Apply the budgets in [Requirements §5](REQUIREMENTS.md#5-lightweight-and-low-resource-requirements-mvp-budgets): virtualize lists, bound queries, load item bodies on demand, and debounce search by 100–200 ms. Cancel or ignore stale search and preview requests so late results cannot replace the current query or selected item. Show useful loading and error states; do not leave stale content visible as though it belongs to the current selection.

## 10. Acceptance scenarios

1. Launch with the vault locked: home shows the centered search, first create card, and accessible items in frequency order. After unlocking, eligible secrets can join the grid. A locked vault exposes no secret metadata.
2. Focus an empty search: the top search layout appears and accessible items sort by updated time. Type a query: matching results sort by relevance. Clear it and leave the search workspace: home returns.
3. Single-click a card from home or search: the split preview opens. Close it: the full results grid returns with its search context intact. Select another card and verify that only the preview changes.
4. Double-click a card from search or preview: its full-page view opens. Back restores the search, filters, sort, and scroll position.
5. Change scope, tag, language, and sort: the displayed cards reflect their combination. Empty results explain how to recover; the create action remains first in grids.
6. Use the plus card and switch item types: drafts remain separate. Note Markdown preview updates after a debounce. Snippets allow a language choice. Secret creation requires an unlocked vault and uses masked custom fields.
7. With default settings, editing a note or snippet requires Save. Enable autosave and verify save status and error recovery. Secret edits always require explicit Save. Leaving with unsaved drafts offers a choice; locking discards any unsaved secret draft immediately.
8. Copy and open items and edit one: usage count and last-updated time affect frequency as specified. Time changes the effective recency contribution. Secret ranking metadata stays encrypted and disappears from the UI when locked.
9. Search a secret label, optional notes, and expiry: only eligible fields match while unlocked. Custom values never match. Locking removes all secret results and closes a visible secret preview or item view.
10. Exercise the main flow with keyboard, increased text scale, reduced motion, empty data, failed save, and vault lock. Controls remain reachable, state changes are clear, and no secret value appears in feedback.
