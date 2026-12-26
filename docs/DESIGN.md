# Stash desktop design

Stash is a native desktop workspace for finding, reading, copying and writing personal information. Give content the most space. Reveal controls when the task needs them. Keep the same geometry, hierarchy and interaction model in Matte Black and Satin White.

## Screen map

| Reference | What to preserve |
| --- | --- |
| [Home](assets/main-page-1.png) | Centered introduction and search above the collection. Trash at left. Vault and Options at right. |
| [Search](assets/main-page-2.png) | Search across the toolbar. Filter and Sort above the expanded grid. |
| [Preview](assets/main-page-3.png) | Results on the left and read-only detail on the right. |
| [Item card](assets/sample-card.png) | Type, title, description, excerpt, tags and opening arrow. |

The sketches are rough base wireframes that capture the initial UI structure and interaction stages. Treat annotations as guidance. `DESIGN.md` and its linked text specifications govern final controls, visibility and behavior. Home can look like Search after scrolling. Only search activation changes the workspace and its default order.

## Find the applicable design

- **Browse, search, preview, open, restore or navigate back.** Read [Workspace and cards](design/workspace.md). Use [Retrieval](requirements/retrieval.md) for filter and ranking rules.
- **Create, edit, add tags or save.** Read [Editor and optional fields](design/editor.md) and the [write contract](requirements/items.md).
- **Style a component, animate scrolling or implement the timer.** Read [Materials and motion](design/material.md), including visual acceptance and renderer fallbacks.
- **Configure the app, build Help or handle errors.** Read [Preferences and feedback](design/preferences.md).
- **Handle authentication, locks or sensitive information.** Apply [Vault](requirements/vault.md) in every view. For retention, transfer and exit behavior use [Data lifecycle](requirements/lifecycle.md).
- **Qualify a release.** Apply the [product constraints and acceptance scenarios](REQUIREMENTS.md).

## Common interaction rules

Use one window. Default to 1200 × 760 logical pixels. Target a minimum of 800 × 540 when the display permits. Restore the last valid size and position within the available display. Reflow controls before sacrificing readability.

Use icons with accessible names and tooltips for familiar actions, including Back, Close, Copy, Edit, Duplicate, Pin, Delete, Reveal, Trash, Vault and Options. Show the tooltip on hover and keyboard focus. Include the shortcut when available. Keep text for Save, Cancel, Restore, Delete permanently, Empty Trash, Add field, Unlock vault, type choices, Filter, Sort and confirmation actions.

Use Ctrl on Windows and Linux and Cmd on macOS. Keep shortcuts fixed. Support complete keyboard navigation, visible focus and logical tab order. Expose roles, names, states and status changes through native accessibility interfaces. Announce results, failures, save state and vault locks without reading secret values. Support text scaling, high contrast and reduced motion. Pair colors with icons, labels or selection outlines.

| Control state | Required feedback |
| --- | --- |
| Hover | Tint the hit area without shifting layout. |
| Keyboard focus | Draw a distinct outline that remains visible on selected controls. Scroll the target into view. |
| Selected or pressed | Persist a checkmark, changed icon or outline after hover ends. Expose the state programmatically. |
| Disabled | Mute the control. Block activation by pointer and shortcut. Make the reason available to keyboard and screen reader users. |
| Destructive | Use an explicit accessible action name and warning treatment. Name the consequence in confirmations. Give initial focus to the safe choice. |
