# Items and writes

[Requirements](../REQUIREMENTS.md) · [Editor interactions](../design/editor.md)

## Stored fields

Each item has a stable ID, type, title, optional description, tags, pin state, creation and update timestamps, deletion state and optional UTC deletion timestamp. Store usage count and frequency score as defined in [retrieval](retrieval.md#frequency-ranking). Pin and favorite refer to one property. Use **Pin** in the interface. Apply [vault storage rules](vault.md) to all secret fields.

- A note contains Markdown source. Markdown is its only language. Treat source as untrusted. Render locally without executing embedded code or fetching remote resources.
- A snippet contains one code block and a manually selected language. Preserve whitespace and indentation. The shared description holds the snippet description.
- A secret requires an explicit name and at least one complete user-defined label/value row. Preserve row order and the full value, including whitespace and line breaks. Support single-line and multiline presentation. Store optional private notes and expiry date/time separately from the description. Each optional field has its own search flag, off by default.

Expiry is informational. Mark an expired secret on its unlocked card and detail view. Show the exact local date and time in detail. Keep reveal, copy and edit available. Expiry never deletes a secret or sends a system reminder.

## Titles and tags

Keep a user-entered title. On first save of an unnamed note, use the first nonempty line without leading Markdown heading markers. For a snippet, use the selected language followed by “snippet”. Limit suggestions to 60 characters. Store the resulting title and leave it stable through edits. Allow manual renaming. Show missing required input beside its field. Never open a metadata review during save.

Match tags case-insensitively. Reuse existing capitalization and reject duplicates within an item. Provide suggestions from accessible items only. Never persist a tag index derived from encrypted fields outside the vault.

## Drafts and commits

Create a separate in-memory draft for each type in a creation session. Switching types preserves each draft without converting content. Commit only the active draft. After creation, fix the saved item's type. Keep any other unsaved drafts available until resolved. Duplicate starts an independent copy with a new identity on save. Start its usage count at zero. Require unlock for a secret copy.

1. Validate the active draft. Preserve all input if validation fails.
2. Commit content, metadata, timestamps and applicable search updates consistently. Create the first record only on explicit save. Update the modification timestamp for actual item edits.
3. After success, refresh the saved excerpt and searchable fields. Apply the [requested save destination](../design/editor.md#saving). Discard stale results from older revisions.
4. On failure, keep the previous saved version visible outside the editor. Retain the draft and offer Retry. Keep a later edit dirty if an earlier save completes.

Manual save is the default. Optional debounced autosave applies to previously saved notes and snippets only. Restart the delay on change. An autosave leaves the editor open. A secret always requires explicit Save or Cancel. Never persist a partial secret draft.

Before navigation, cancellation or normal shutdown that would lose changes, offer Save, Discard or Stay. Account for each unsaved draft. Keep invalid drafts open for correction. Successfully committed changes need no warning. A vault lock overrides draft retention immediately.
