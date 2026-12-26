# Items and writes

[Requirements](../REQUIREMENTS.md) · [Editor interactions](../design/editor.md)

## Stored fields

Each item has a stable ID, type, title, optional description, tags, pin state, creation and update timestamps, deletion state and optional UTC deletion timestamp. Store usage count as defined in [retrieval](retrieval.md#frequency-ranking); compute frequency scores dynamically. Pin and favorite refer to one property. Use **Pin** in the interface. Apply [vault storage rules](vault.md) to all secret fields.

- A note contains Markdown source. Markdown is its only language. Treat source as untrusted. Render locally without executing embedded code or fetching remote resources.
- A snippet contains one code block and a manually selected language. Preserve whitespace and indentation. The shared description holds the snippet description.
- A secret requires an explicit name and at least one complete user-defined label/value row. Preserve row order and the full value, including whitespace and line breaks. Support single-line and multiline presentation. Store optional private notes and expiry date/time separately from the description. Each optional field has its own search flag, off by default.

For secrets, reject a blank or whitespace-only name. Trim labels and allow repeated labels. Address rows by position or stable row ID. Ignore a row only if both inputs are empty. Require a nonblank label and a nonempty value on every other row. Whitespace in a value is literal. Block saving on any incomplete row or invalid expiry. Preserve all rows for correction.

Expiry is informational. Mark an expired secret on its unlocked card and detail view. Show the exact local date and time in detail. Keep reveal, copy and edit available. Expiry never deletes a secret or sends a system reminder.

## Titles and tags

Keep a nonblank user title. Treat a whitespace-only title as absent. Require a title or non-whitespace source for notes and snippets. A titled item can have an empty body. On first save of an unnamed note, use the first line with visible text after stripping Markdown formatting and heading markers. Skip empty headings. If only formatting remains, use “Untitled note”. For a snippet, use the selected language followed by “snippet”. Limit suggestions to 60 characters. Store the resulting title and leave it stable through edits. Allow manual renaming. Show missing required input beside its field. Never open a metadata review during save.

Trim surrounding whitespace. Preserve spaces within tags. Accept 1–64 Unicode code points after trimming. Reject empty or longer input without truncation. Match tags case-insensitively. Reuse existing capitalization and reject duplicates within an item. Use only accessible, saved tags in the current collection. Exclude Trash-only tags from editors. Omit assigned tags. Rank prefixes before other substring matches. Within each group sort alphabetically ignoring case, then by stored spelling. On lock, immediately remove secret-only suggestions and reset the highlight. Reject stale selections and pending responses. Never persist a tag index derived from encrypted fields outside the vault.

## Drafts and commits

Hold a single active in-memory draft at a time (parallel multi-draft creation sessions are [deferred post-v1](../FUTURES.md)). For a blank new draft or a saved item, dirty state is value-based: reverting all edited fields back to the exact initial or last-committed values returns the draft to clean. View-mode changes (Editor/Split/Preview) do not dirty a draft; stored fields (including snippet language) do. After creation, fix the saved item's type and disable the other type tabs. Creation and modification times are system-managed and read-only.

### Duplicate an item

**Duplicate** opens an independent, unsaved editor of the source type with the other type tabs disabled. Require an unlocked vault before copying a secret. Suggest “Copy of {title}”. Copy source content, language, description, tags, ordered fields, private notes and expiry where applicable. Start unpinned with both private search flags off. Use normal masking. A duplicate starts dirty and stays dirty until saved or discarded (even if edited and reverted to the copied values). Backing out without saving leaves the source unchanged. Lock discards a secret copy. On first save assign a new ID, fresh timestamps and zero uses.

### Commit a revision

1. Validate the active draft. Preserve all input if validation fails.
2. Commit content, metadata, timestamps and applicable search updates consistently. Create the first record only on explicit save. Advance `updated_at` on committed changes to content or metadata, including tags, description and pin changes from any view. Leave it unchanged for no-op saves.
3. After success, refresh the saved excerpt and searchable fields. Invalidate older results. Reapply the originating query, filters and sort to the committed revision. Preserve the scroll anchor and selection by ID. Update open detail if it still qualifies. Otherwise close stale detail and focus the nearest remaining card or search field on return. Never clear filters to reveal the saved item.
4. On failure, keep the previous saved version visible outside the editor. Retain the draft and offer Retry. Keep a later edit dirty if an earlier save completes.

Manual save is the default. Optional debounced autosave applies to previously saved notes and snippets only. Restart the delay on change. An autosave leaves the editor open. A secret always requires explicit Save (leaving via Back prompts if dirty). Never persist a partial secret draft.

## Leaving or continuing a session

Use the [save destinations](../design/editor.md#saving) only after the active revision commits. Wait for pending writes before deciding which changes remain. Never treat a newer revision as saved. If the active draft changes during a write, suspend the requested tab switch or destination and keep the newer revision open.

- **Save and return** saves the active draft and returns to the originating workspace.
- **Back, type-tab switch, navigation away and normal quit** resolve the active draft when dirty, focusing **Stay** by default. Switching tabs on a clean draft switches immediately without prompting. When switching from a dirty Note or Snippet to a locked or unconfigured **Secret**, run the dirty-draft guard **first** (before opening Vault setup/unlock): execute **Save** or **Discard** first, then open setup/unlock; on setup/unlock success open a blank Secret draft; on cancel, stay on the just-saved item (type tabs disabled) after **Save**, or return to a blank draft of the previous type after **Discard**. For a clean Note/Snippet switching to a locked/unconfigured Secret, open setup/unlock directly and return to the clean previous-type draft on cancel.
- **Save** appears in the exit or tab-switch prompt only for a valid draft. Otherwise explain the first error and offer only **Discard** and **Stay**. Disable invalid editor save actions with the same explanation. A shortcut on invalid input shows the error without writing. Focus the first invalid field, expanding its property if needed.
- **Stay** stops the tab switch or exit. Preserve unresolved input and return focus to the error or prior edit position. **Discard** drops the active draft. **Save** commits the active draft and continues the pending tab switch or exit. A failed write stops the tab switch or exit. Resume the original destination only after resolution finishes.
- **Keep editing** retains the saved item with the saved type fixed and the other type tabs disabled.
- **Save and start a new entry** stays in the editor, resets to a blank draft of the same type, and **re-enables all three type tabs** (even when triggered from an existing item or after **Keep editing**). Reset title, body, description, tags, pin, private notes, expiry, both search flags, selection, scroll and undo history. Reset language to Markdown or Plain text as applicable. Start a secret with one blank masked row. Retain no previous field data or reveals. Restore initial input focus.

[Vault lock](vault.md#lock-transitions) always overrides draft retention and cancels any pending secret-draft decision.
