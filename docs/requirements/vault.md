# Vault

[Requirements](../REQUIREMENTS.md) · [Security preferences](../design/preferences.md#security) · [Timer geometry](../design/material.md#vault-perimeter)

## Setup and unlock

The vault protects secrets separately from notes and snippets. Defer setup until the user invokes Vault, selects Secret for creation or filtering, or accesses an unconfigured vault setting. Use a focused single-step dialog.

Ask for a 4-digit numeric PIN and confirmation (digits only, preserving leading zeros). Provide Reveal toggles. State that recovery is [deferred in v1](FUTURES.md) and forgetting the PIN makes secrets unrecoverable. Commit the vault and its credentials atomically. Cancellation, interrupted setup or failed commit leaves no configured vault. Clear temporary data. Restore the initiating safe view. On success open the vault and resume the initiating action.

Show a compact centered unlock dialog over the current workspace. Include a lock icon, **Unlock vault**, a focused masked 4-digit PIN field, Reveal, Unlock and Cancel. Enter submits. Escape cancels. Apply a lightweight in-app cooldown after repeated failed attempts while keeping the dialog usable. Cancellation restores the preceding safe state and non-secret drafts. Success resumes the initiating action.

**Change PIN** requires the current 4-digit PIN before setting and confirming a new PIN. Rewrap the vault key without losing items. Atomically install the new credential; cancellation or failure preserves the prior PIN. Previously created snapshots retain their own credentials. Normal viewing and copying while unlocked need no further prompt. Master password, recovery key and in-app destructive vault reset are [deferred post-v1](FUTURES.md).

## Storage boundary

Use Argon2id (tuned for v1 latency and memory budgets) with a stored salt and KDF parameters to derive a key-encryption key from the 4-digit PIN, wrapping a random vault key (DEK). Encrypt each secret payload with authenticated encryption. Prefer XChaCha20-Poly1305. Keep the credential layer isolated so a future [master password and recovery key](FUTURES.md) can replace the PIN without redesigning secret storage.

Because a 4-digit PIN has only 10,000 combinations, v1 encryption provides casual/local privacy (keeping secrets out of plaintext SQLite, WAL, logs and crash reports) rather than strong offline brute-force resistance against a copy of the database or backup. Pair it with in-app failed-attempt cooldown.

Limit plaintext secret row data to ID, type, creation timestamp, deletion state and deletion timestamp. Encrypt the name, description, tags, pin, custom labels and values, private notes, expiry, search preferences, update timestamp (`updated_at`) and usage count. Do not store a persisted `frequency_score`. Expiry belongs inside the payload. Deletion time must support retention cleanup while locked.

Decrypt only in unlocked memory. Keep secret plaintext out of persistent indexes, ordinary exports, logs, error details and crash reports. Never expose secret metadata, matches, suggestions, counts or ranks while locked. Apply this rule to navigation history, cached previews and Trash.

## Lock transitions

The rounded-square Vault control starts setup, unlocks or locks directly according to state. Show the current state and next action in its icon and tooltip. Provide **Lock now** in Security and Ctrl/Cmd+Shift+L throughout the app.

Start locked on launch and restart. Lock on quit, manual request, inactivity and enabled sleep or minimize events. Count deliberate app input as activity. Rendering, background work and timer updates cannot extend a session. Use elapsed time for inactivity. Recheck on resume before presenting sensitive views.

At 60 seconds remaining, show one discreet inline warning beside editor status if any secret draft is dirty. Show it immediately if changes begin later. Include inactive drafts. Avoid focus changes. Remove it when the risk ends. Explain that saving or continuing work prevents loss. Never delay a lock for confirmation. On lock:

1. Invalidate pending vault work and clear decrypted data, cached secret ranking metadata, cached result order (`cached_order`), selection, reveal state, secret-only tags, and secret drafts, including drafts on inactive type tabs. Apply the [two-layer filter rules](retrieval.md#stackable-filters) to active filters and Back history.
2. Close secret details and apply the resulting destination (locked scope, filtered accessible results with inline banner, or unfiltered Home/Trash redirect for a secret-only tag). Preserve unrelated work. Inform the user if an unsaved secret draft was discarded.
3. Clear the owned clipboard value under the rule below. Remove the timer. Unlocking must not resurrect discarded drafts.

Emit one discreet, accessible toast on every vault lock transition (manual or automatic, excluding quit). Use the most specific applicable message. Never include item names, tag names, counts or query text.

| Interrupted work | Notice and destination |
| --- | --- |
| Reading or previewing a secret | “Vault locked.” Close the document and restore safe results. |
| Active dirty secret | “Vault locked. Unsaved secret changes were discarded.” Return to safe results or a remaining ordinary draft. |
| Editing another type with a dirty secret draft | “Vault locked. The unsaved secret draft was discarded.” Keep the current editor, caret and draft. |
| Searching unlocked secret fields | “Vault locked. Secret search is unavailable.” Refresh accessible results. Keep a pure `Type = [Secrets]` or `Expiry` scope temporarily behind Unlock. |
| All other locks (manual, idle on ordinary view, mixed `Type`, or secret-only tag redirect) | “Vault locked.” Keep the applicable view or redirect to unfiltered Home/Trash. |

Prioritize notices in order: draft loss > reading or preview > secret search > generic “Vault locked.” Apply search feedback to an explicitly `Type = [Secrets]`/`Expiry` search or a nonempty query using unlocked secret fields regardless of matches, **except** never apply it to secret-only tag redirects or mixed `Type` views (emit “Vault locked.” so no tag existence or secret presence leaks).

## Reveal and copy

Mask values on cards permanently. Mask inputs and opened fields by default. A user can disable default masking for opened Preview and item views. Allow independent reveal, hide and copy for each value. Apply these rules in priority order.

1. Lock removes sensitive content immediately.
2. Application deactivation or minimization conceals all values and cancels reveals, even with default masking off. Returning keeps them concealed. Moving focus between fields inside Stash does not cancel a reveal.
3. A temporary reveal ends at its own deadline, item change or view closure. Hiding a field ends its timer.
4. Apply the default only on a fresh authorized Preview or full-page open. After deactivation require explicit Reveal or a new open. Editors always start masked.

Never automatically announce a value.

Copy the complete value even when masked. Clear on timeout, lock or shutdown, whichever occurs first. Clear only if the clipboard still contains the Stash copy. Track clipboard ownership and copy generation. A later copy supersedes the previous timer, even if the text is identical. Never overwrite unrelated clipboard content.
