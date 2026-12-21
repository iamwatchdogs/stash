# Editor and optional fields

[Design](../DESIGN.md) · [Items and writes](../requirements/items.md) · [Editor preferences](preferences.md#editor)

## Creation and editing

Use the full page. Put Back at left, then a compact segmented control with icons and visible **Note**, **Snippet** and **Secret** labels. Use a dropdown if space is insufficient. Place type-specific controls and Save at right. Keep the title above the editor. Focus the body for a new note or snippet. Focus Name for a new unlocked secret. Fix the type when editing an existing item.

Switching type restores its own draft, selection and scroll position. If Secret requires setup or unlock, complete that flow before accepting secret input. On cancellation return to the previous safe draft. Provide explicit Cancel for secrets.

- **Note** uses Markdown only. Group Editor, Split and Preview icons with tooltips. Editor fills the width. Split places source on the left and rendered output on the right. Preview fills the width with rendered content. Debounce rendering from the latest unsaved draft. Preserve source position across modes. A draft preview never updates a collection card.
- **Snippet** uses the same writing area with a manual language picker in place of Markdown controls. Show one monospace code block with syntax highlighting. Apply line numbers, indentation and wrapping from preferences.
- **Secret** replaces the writing area with the form below. Keep a direct [Vault button](material.md#vault-perimeter). Apply the [lock and reveal rules](../requirements/vault.md).

## Details strip

Keep a full-width strip immediately below the title and above the scrolling content. Use a muted tag icon, quiet divider, descriptive placeholder and expansion chevron. Make the full strip clickable. Tint it subtly on hover, keyboard focus and expansion.

When empty, show “Add tags, description or pin” and include private notes and expiry for secrets. Otherwise show a one-line summary. Use tag names and overflow count for notes and snippets. For secrets use a tag count. Indicate populated fields by name or state, such as “Pinned” and “Expiry set”. Omit private content, values and dates. Truncate overflow.

## Floating properties

Anchor the same panel below the strip or near the pointer through **Edit details** in the editor context menu. Retain standard editing commands. Ctrl/Cmd+I toggles Details. Constrain the panel to the window. Target 400–440 logical pixels in width. Adapt to available space and scroll internally when needed. Overlay the editor without changing its dimensions or scroll position.

Use rounded corners, subtle elevation and minimal separators. Align muted labels in a fixed left column and values on the right. Make each row activate its field. Show input outlines on hover or focus. Omit a redundant heading and panel actions.

1. **Tags** receives initial focus. Show compact removable chips and an inline **Add tag** input. Suggest existing tags dynamically with prefix matches first. Support arrow keys and mouse selection. Enter accepts the highlighted choice or creates a tag if none is selected. Apply [tag identity and privacy](../requirements/items.md#titles-and-tags).
2. **Description** grows with its content.
3. **Pin** uses a compact toggle.
4. **Private notes** and **Expiry** appear only for secrets. Expand each row independently. Show a multiline input or date/time picker and its own **Include in search** checkbox while expanded. Retain values and flags on collapse.

Tab and Shift+Tab traverse controls. Escape, outside click or the strip closes the panel. Write changes directly to the active draft. Restore the previous caret, selection and scroll position. Dismissal neither discards edits nor commits the item. Check that reopening through another entry point shows the same data.

## Secret fields

Start with one blank row and **Add field**. Use a compact label column and a wider masked value. Provide individual Reveal/Hide, Copy, Expand/Collapse and Remove icons. Stack the label above the value when narrow. Keep each row's actions aligned with its value.

Expand automatically on multiline paste or beyond 128 characters. Allow manual expansion. Preserve the full text and masking in both modes. Block collapse if line breaks would be lost. Copy the full value without requiring reveal. Place errors beside the relevant input without repeating sensitive text.

## Saving

The Save button follows the user's preference. Shortcuts keep their meaning regardless of that preference.

- **Save and return** (Ctrl/Cmd+S) commits the item and restores the originating workspace.
- **Save and start a new entry** (Ctrl/Cmd+Enter) commits the item and opens a blank draft of the same type.
- **Keep editing** commits the item and retains the editor position.

Apply the destination only after a successful commit. Use [title fallbacks and draft safeguards](../requirements/items.md#drafts-and-commits). An empty optional field never opens a prompt. Show Unsaved, Saving, Saved or a recoverable error inline. When autosave is enabled, explain that it starts after the first explicit save.
