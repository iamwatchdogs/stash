# Implementation choices for open questions

[Requirements](../REQUIREMENTS.md) · [Design](../DESIGN.md)

The interview left the following details open. Use these decisions for v1 implementation and testing unless revised. The linked sections own the rules. These choices do not add user preferences beyond those listed in Settings.

| Area | Decision selected for v1 | Reason |
| --- | --- | --- |
| [Draft exits](items.md#leaving-or-continuing-a-session) | Hold a single active draft with a dirty type-switcher guard (**Stay** focused by default) and uniform **Back** control; defer parallel multi-draft sessions and Secret `Cancel` to [FUTURES.md](../FUTURES.md). | Prevent accidental data loss with minimal v1 complexity. |
| [Validation and duplication](items.md) | Accept title-only documents, ignore blank rows, preserve repeated labels and reset private search consent on copies. | Avoid losing input or silently expanding search access. |
| [Tag identity](items.md#titles-and-tags) | Bound tag length, preserve internal spaces and scope suggestions by collection. | Keep chips manageable and exclude inaccessible terms. |
| [Vault](vault.md) | Use a minimal 4-digit PIN wrapping the vault key (DEK) in v1; defer master password, recovery key, reset and secret export to [FUTURES.md](../FUTURES.md). Require a fresh open for the unmasked preference after deactivation. | Keep v1 simple and swappable while preventing incidental disclosure. |
| [Trash](lifecycle.md#retention-and-restoration) | Revoke secret Undo on lock. Require a new Restore action after unlock. | Remove sensitive actions from stale sessions. |
| [Retrieval](retrieval.md) | Match all terms, combine expiry states with OR and keep Relevance strongest first. Use initial internal ranking constants. Count committed metadata changes as updates. Split lock-time filter state into in-session saved state and temporary UI memory; redirect secret-only tag filters silently to unfiltered Home/Trash. | Make matching, ordering and lock behavior reproducible without side-channel leaks. |
| [Workspace](../design/workspace.md) | Clear a query before leaving Search. Use an adjustable implementation target for the excerpt fade and explicit empty-content fallbacks. | Keep recovery predictable and text readable. |
| [Editor](../design/editor.md) | Use independent Split scrolling, a short render debounce, nested dismissal and safe row removal. | Preserve source position and avoid accidental loss. |
| [Preferences](../design/preferences.md) | Start reminders off and scheduled backups on a daily interval when enabled. Limit font, timing and motion choices. | Avoid unsolicited notifications and keep configuration small. |
| [Delivery](lifecycle.md#reminders) and [feedback](../design/preferences.md#feedback) | Persist daily reminder suppression. Queue individual Undo actions. Preserve article history in Help. | Keep navigation and recovery available across interruptions. |

## Traceability to the documentation audit

The identifiers refer to the reported findings. Follow the specification links for the current rules and the suite links for observable results.

| Findings | Authoritative sections | Acceptance suite |
| --- | --- | --- |
| H01–H02, B03, B05, E01–E06 | [Items and writes](items.md), [editor](../design/editor.md) | [Editing](acceptance/editing.md) |
| H03–H04, H10, T01–T06 | [Retention, reminders and backup](lifecycle.md), [notification controls](../design/preferences.md#notifications) | [Lifecycle](acceptance/lifecycle.md) |
| H05–H07, B06, V01–V10 | [Vault](vault.md), [secret rows](../design/editor.md#secret-fields), [timer](../design/material.md#vault-perimeter) | [Security](acceptance/security.md), [presentation](acceptance/visual.md) |
| H08, W01–W06, C01–C04, B02 | [Workspace and cards](../design/workspace.md) | [Workspace](acceptance/workspace.md) |
| H09, S01–S09 | [Scope](../REQUIREMENTS.md#scope-limits), [retrieval](retrieval.md), [highlighting](../design/preferences.md#appearance) | [Ordinary collection](acceptance/workspace.md), [Trash](acceptance/lifecycle.md) |
| D01–D06 and tag edge cases | [Details](../design/editor.md#details-strip), [tag identity](items.md#titles-and-tags) | [Editing](acceptance/editing.md) |
| P01–P05 and Help | [Settings](../design/preferences.md), [Help](../design/preferences.md#help) | [Presentation](acceptance/visual.md) |
| M01–M06, F01–F05 | [Materials](../design/material.md), [feedback](../design/preferences.md#feedback), [control states](../DESIGN.md#common-interaction-rules) | [Presentation](acceptance/visual.md), [Undo](acceptance/lifecycle.md) |
| B01, B04, B07 | [Platform constraints, release builds and qualification](../REQUIREMENTS.md) | [All suites](../REQUIREMENTS.md#release-acceptance) |
