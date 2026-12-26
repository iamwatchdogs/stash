# Workspace and cards

[Design](../DESIGN.md) · [Retrieval rules](../requirements/retrieval.md) · [Scroll treatment](material.md#home-collapse)

## Home and Search

Keep Trash at the far left and Vault and Options at the far right on Home, Search, Preview and Trash. Use rounded-square utility buttons. Reserve branding for expanded Home. Center **Stash** in medium or semibold type above the smaller muted tagline **Notes, snippets, and secrets.** Leave generous space around the centered search field. Give it a leading search icon, a clear action, an accessible name and a trailing Ctrl/Cmd+K hint when space permits.

Whenever unfiltered Home has no accessible items, including first launch, last deletion and locked-only collections, show the creation card and “Your stash is empty. Create a note, snippet, or secret to get started.” Skip onboarding. Use [on-demand vault setup](../requirements/vault.md#setup-and-unlock).

| Event | Result |
| --- | --- |
| Scroll Home | Collapse or restore the introduction continuously. Preserve the collection and order. |
| Focus Home search or press Ctrl/Cmd+K | Enter Search. Move the same focused field into the toolbar. Retain filters. |
| Clear the query | Keep Search expanded while the user interacts with the field or results. |
| Leave empty Search by clicking unused background or pressing Escape | Restore Home and its sort. |
| Click a card or press Space on a focused card | Show Preview. A different selection replaces its content. |
| Double-click a card, activate its arrow or press Enter | Open the full-page item. |
| Close Preview | Restore the originating Home, Search or Trash grid. |
| Back from an item, Settings or Help | Return to the prior view, including Preview when opened from there. |
| Select the plus card or press Ctrl/Cmd+N where creation is available | Open a new Note in the [creation page](editor.md). |

A nonempty query survives focus loss. Moving focus to Filter, Sort, a card or Preview keeps the workspace active. Handle one layer per Escape. Close the innermost popup, then Preview. On a locked temporary secret scope (`Type = [Secrets]` or `Expiry`), Escape clears and drops that temporary scope before unwinding Search. In Search clear a nonempty query and retain input focus. From empty Search return to Home. Skip absent layers. Preserve ordinary filters. Treat a double-click as one open operation. Keep its original target through grid reflow. A transient first click must not insert an unwanted Preview into Back history.

Remember the in-session workspace, query, filters, sort and direction, selection, scroll anchor, header position and focus. Restore by item ID after changes. If the item disappears, close stale detail and focus an adjacent result or search. Never restore data revoked by a vault lock. Strip secret-only filters from in-session saved state and Back history on lock; keep non-metadata temporary locked scopes (`Type = [Secrets]`, `Expiry`, or `Secrets` inside a mixed `Type`) only in memory across Home ↔ Search until Unlock, Clear filters, Escape, other navigation or quit.

## Collection controls

Align Filter and Sort to the right above the collection. Keep them accessible after collapse. Place them above the results column in Preview. Open a compact Filter dropdown with stackable sections, checkmarks, individual removal and Clear all. Show only the visible active selection count on the closed control, such as **Filter (3)**. Update results immediately and keep the dropdown open for further choices. Escape or outside click closes it. Show the selected sort and direction on Sort.

Choose empty messages using accessible results only. For a temporary locked pure-secret scope (`Type = [Secrets]` or `Expiry`), show the locked state with **Unlock** and **Clear filters**. For a mixed `Type` view while locked (no `Expiry`, no secret-only tag), keep accessible results visible with an inline banner *“Secrets are hidden while locked.”* and **Unlock** (no secret count). For a secret-only tag redirect, show unfiltered Home (or unfiltered Trash) with no empty-filter message and no secret hint. With filters and no matches show “No items match these filters” and Clear filters. Otherwise a nonempty query with no matches shows “No matches” and Clear search. With neither constraint use “No items to search” in Search and “Trash is empty” in Trash. Never distinguish a locked-only collection from an empty one. Keep creation available only on unfiltered Home and the empty, unfiltered Search grid. Hide it in Preview, filtered results, nonempty searches and Trash. Enforce the same restrictions for the creation shortcut. Never offer creation as a no-results action.

## Cards

Use about four columns at reference width. Adapt to window size and scale. Keep equal heights within a layout. The translucent creation card comes first whenever eligible. Match the ordinary card width, height and corner radius. Give it a dashed border, centered plus and small muted **Create item** label. Exclude it from result counts.

1. Show the type icon and label. Include the language for snippets. Place a small pin indicator at the upper right when pinned.
2. Allow up to two lines each for title and optional description. Ellipsize overflow without changing stored strings.
3. Give remaining space to a bounded saved excerpt. Reclaim unused description space. Render basic Markdown or highlighted code with indentation. On unlocked secret cards show labels and uniform masks, regardless of reveal preferences. Ellipsize long labels. Reserve the last available row for “+N more fields” on overflow. Show expired status when applicable. Use muted “No preview text” for unrenderable notes and “Empty snippet” for empty code.
4. Fade only overflowing excerpt text at its lower edge. Start fully opaque and target 45% opacity on the last line. Raise this floor if needed for contrast in either theme. Keep metadata and controls clear.
5. Align a subtle divider, one row of tags, a +N overflow count and a bottom-right Open arrow. Separate action hit areas from card selection.

Show selection with a visible outline and state change. Keep keyboard focus fully below the [upper transition](material.md#collection-transition). Cards concealed by the toolbar must not take clicks intended for controls.

## Preview and full-page items

Start with a 28% results column and 72% detail panel. Arrange one card per row in a single vertical list. Scroll the list and detail independently. Allow divider dragging within usable minimum widths. Double-click to reset. Remember adjustments for the session. If either pane cannot fit its minimum width, show only detail or only the list. Provide **Back to results** from detail. Preserve both scroll positions, selection and split ratio. Restore the split when space permits with Preview active. After opening Preview, resizing either pane or window, changing scale or returning from an item, scroll minimally to keep the selected card fully visible below the controls. Apply this to pointer and keyboard selection whenever the list is visible.

**Preview** places the title, optional description and read-only tags at upper left. Align Pin/Unpin, Edit, Duplicate, Delete, Open and Close at upper right. Place actual content below metadata. Reserve tag removal for editing.

**Full-page viewing** replaces the collection. Keep Back at left and Edit and More at right. Put Pin, Duplicate and Delete in More. Keep direct Vault access for secrets. Keep the toolbar fixed. Scroll the document independently of the hidden collection. Start with the title, then optional description, read-only tags and full content. Omit empty metadata rows. Restore the document position on return from editing.

Show rendered Markdown for notes and syntax-highlighted monospace code with language for snippets. In both views place Copy at the upper-right content boundary for notes and snippets. Make Copy the primary snippet action. For unlocked secrets provide per-field Reveal and Copy, private notes and expiry when present; masked fields stay at a uniform single-line height (like cards) without auto-expanding. Search inclusion does not control visibility. Edit opens the editor. Preserve the originating view through completion.

## Trash

Toggle Trash to enter or leave. Start with the expanded collection, an empty **Search Trash** field, no filters and newest deletions first. Mark Trash as pressed with a persistent visible highlight. Place an icon and **Empty Trash** label immediately beside it only in Trash. Show the same scoped search and preview controls. Escape dismisses menus and Preview first, clears a remaining query, then exits. Leaving restores the prior workspace.

Allow read-only inspection, copy, authorized reveal, Restore and Delete permanently. Hide editing, duplication, pin changes and creation. Keep a generic unlock hint while locked, independent of whether deleted secrets exist. Apply the same [two-layer lock-filter rules](../requirements/retrieval.md#stackable-filters) against Trash items; a secret-only tag redirects to unfiltered Trash.

When enabled, show remaining time on each card, such as “3 days remaining” or “Expires today”. Use a muted warning during the final three days regardless of reminder settings. Show the exact local deletion deadline in Preview and full-page detail. Distinguish this from a secret's own expiry. Apply [retention and restoration](../requirements/lifecycle.md#retention-and-restoration).
