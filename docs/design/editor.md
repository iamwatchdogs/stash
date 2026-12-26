# Editor and optional fields

[Design](../DESIGN.md) · [Items and writes](../requirements/items.md) · [Editor preferences](preferences.md#editor)

## Creation and editing

Use the full page. Put Back at left, then a compact segmented control with icons and visible **Note**, **Snippet** and **Secret** labels. Use a dropdown if space is insufficient. Place type-specific controls and Save at right. Keep the title above the editor. Focus the body for a new note or snippet. Focus Name for a new unlocked secret. All three type tabs are enabled on a blank or unsaved creation draft; disable the other type tabs when editing an existing item (including after first save via **Keep editing**) and when duplicating.

Hold one active draft at a time. Switching tabs on a clean draft switches immediately. Switching tabs while dirty opens the [dirty type-switcher guard](../requirements/items.md#leaving-or-continuing-a-session) with **Stay** focused by default (**Save / Discard / Stay** when valid, **Discard / Stay** when invalid). If Secret requires setup or unlock, run the guard first on a dirty Note or Snippet, execute **Save** or **Discard**, then open setup/unlock (on cancel, stay on the saved item after **Save** or return to a blank previous-type draft after **Discard**; for a clean draft return to that clean draft). Use **Back** uniformly for all three types; there is no separate Secret Cancel button.

- **Note** uses Markdown only. Group Editor, Split and Preview icons with tooltips. Editor fills the width. Split places source on the left and rendered output on the right. Preview fills the width with rendered content. Apply Note wrapping and line numbers plus shared indentation preferences. Render from the latest unsaved draft. Preserve source position across modes. A draft preview never updates a collection card.
- **Snippet** uses the same writing area with a manual language picker in place of Markdown controls. Show one monospace code block with syntax highlighting. Apply line numbers, indentation and wrapping from preferences.
- **Secret** replaces the writing area with the form below. Keep a direct [Vault button](material.md#vault-perimeter). Apply the [lock and reveal rules](../requirements/vault.md).

### Markdown rendering

Render immediately when a rendered pane first becomes visible. Debounce later edits by 150 ms after the last change. Cancel superseded work. Accept output only for the current draft, revision and visible mode. Returning to Editor hides the output immediately. Never display another draft's render. Treat malformed syntax as literal text where possible. If rendering fails, show escaped source and preserve editing.

Scroll Split panes independently. When two readable panes cannot fit, disable Split with an explanation. Use Editor for a requested Split until space returns. Preserve the preference and both positions. An explicit mode change cancels automatic restoration.

## Details strip

Keep a full-width strip immediately below the title and above the scrolling content. Use a muted tag icon, transparent resting background, subtle bottom border, descriptive placeholder and expansion chevron. Make the full strip clickable. Tint it subtly on hover, keyboard focus and expansion.

When empty, show “Add tags, description or pin” and include private notes and expiry for secrets. Otherwise show a one-line summary. Use tag names and overflow count for notes and snippets. For secrets use a tag count. Indicate populated fields by name or state, such as “Pinned” and “Expiry set”. Omit private content, values and dates. Truncate overflow.

## Floating properties

Open the panel below the strip with their left edges aligned. The **Edit details** command in the editor context menu opens the same panel near the pointer. Retain standard editing commands. Ctrl/Cmd+I toggles Details. Use the strip anchor for the shortcut. If space below is insufficient, flip above when it fits. Otherwise choose the roomier side. Clamp horizontally within the window. Target 400–440 logical pixels in width. Adapt to available space and scroll internally when needed. Overlay the editor without changing its dimensions or scroll position.

Use rounded corners, subtle elevation and minimal separators. Align muted labels in a fixed left column and values on the right. Make each row activate its field. Show input outlines on hover or focus. Omit a redundant heading and panel actions.

1. **Tags** receives initial focus. Show compact removable chips and an inline **Add tag** input. Suggest existing tags dynamically with prefix matches first. Support arrow keys and mouse selection. Enter accepts the highlighted choice or creates a tag if none is selected. Apply [tag identity and privacy](../requirements/items.md#titles-and-tags).
2. **Description** grows with its content.
3. **Pin** uses a compact toggle.
4. **Private notes** and **Expiry** appear only for secrets. Expand each row independently. Show a multiline input or date/time picker and its own **Include in search** checkbox while expanded. Retain values and flags on collapse. Mark each enabled row with an accessible search icon even when collapsed. In the closed strip indicate which properties are searchable by name only.

Tab and Shift+Tab traverse controls. While suggestions are open, Escape dismisses only the list. Enter handles only the tag input. Backspace in an empty input focuses the last chip. A second Backspace removes the focused chip. Typing resumes in Add tag.

Write changes directly to the active draft. Escape from the panel, the shortcut or the strip closes it and restores keyboard focus to the previous editor field, including caret, selection and scroll. On outside click preserve that state unless the click explicitly targets another control or caret position. Honor the clicked target once. Dismissal neither discards edits nor commits the item. Check that reopening through another entry point shows the same data.

## Secret fields

Start with one blank row and **Add field**. Use a compact label column and a wider masked value. Provide individual Reveal/Hide, Copy, Expand/Collapse and Remove icons. Stack the label above the value when narrow. Keep each row's actions aligned with its value.

Use the same fixed mask glyph pattern for all nonempty values. Never encode character count, line count or original line breaks in the mask text itself. Use a common expanded height with internal scrolling. In the unlocked editor, content-driven auto-expansion and collapse blocking are intentional usability exceptions; unlocked cards and masked Preview/full-page fields remain equal-height and uniform within a layout (never content-expanded). Confirm removal of a row with any input without echoing its contents. Remove empty rows directly.

Expand automatically on any line break, including multiline paste, or beyond 128 Unicode code points. Allow manual expansion. Preserve the full text and masking in both modes. When edited back to 128 code points or fewer on a single line, stay expanded until the user manually collapses the row. Block collapse if line breaks would be lost by disabling the Collapse control with a tooltip (without echoing sensitive text). Copy the full value without requiring reveal. Place errors beside the relevant input without repeating sensitive text.

## Saving

The Save button follows the user's preference. Shortcuts keep their meaning regardless of that preference.

- **Save and return** (Ctrl/Cmd+S) commits the item and restores the originating workspace.
- **Save and start a new entry** (Ctrl/Cmd+Enter) commits the item, opens a blank draft of the same type and re-enables all three type tabs.
- **Keep editing** commits the item, retains the editor position and keeps the other type tabs disabled (saved type fixed).

Apply the destination only after a successful commit. Use [title fallbacks and draft safeguards](../requirements/items.md#drafts-and-commits). An empty optional field never opens a prompt. Show Unsaved, Saving, Saved or a recoverable error inline. When autosave is enabled, explain that it starts after the first explicit save.
