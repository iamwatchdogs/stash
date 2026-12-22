# Vault

[Requirements](../REQUIREMENTS.md) · [Security preferences](../design/preferences.md#security) · [Timer geometry](../design/material.md#vault-perimeter)

## Setup and recovery

The vault protects secrets separately from notes and snippets. Defer setup until the user invokes Vault, selects Secret for creation or filtering, or accesses an unconfigured vault setting. Use a focused two-step dialog.

1. Ask for a master password and confirmation. Provide reveal controls and strength feedback. State that loss of both the password and recovery key makes the secrets unrecoverable.
2. Generate and display a one-time recovery key. Provide Copy and Save to file. Require acknowledgment of safe storage before completing setup. Open the vault and resume the initiating action.

Keep setup provisional through acknowledgment. Commit the vault and its credentials together. Cancellation, interrupted setup or failed commit leaves no configured vault or usable provisional key. Clear temporary data and owned clipboard copies. Explain that any file the user saved before cancellation is invalid. Restore the initiating safe view.

Show a compact centered unlock dialog over the current workspace. Include a lock icon, **Unlock vault**, a focused masked password field, Reveal, Unlock, Use recovery key and Cancel. Enter submits. Escape cancels. Failure keeps the dialog usable. Cancellation restores the preceding safe state and non-secret drafts. Success resumes the initiating action.

Recovery permits a new master password and rewrapping of the vault key without losing items. Require the current master password again for ordinary password changes, viewing or regenerating the recovery key, and plaintext secret export. For recovery, verify the current key and confirm the new password. For both recovery and regeneration, generate and display a replacement key using step 2. Require storage acknowledgment again. Atomically install the new credentials and invalidate the old recovery key in the active vault. A successful recovery consumes the key exactly once. Cancellation or failure preserves the prior credentials and invalidates the proposed key. Clear provisional copies as in setup. Previously created snapshots retain their own credentials. Normal viewing and copying while unlocked need no further prompt.

## Storage boundary

Use Argon2id with benchmarked parameters for password-based key derivation. Store the salt and KDF parameters. Support separate password and recovery access to the vault key. Encrypt each secret payload with authenticated encryption. Prefer XChaCha20-Poly1305.

Limit plaintext secret row data to ID, type, lifecycle timestamps and deletion state. Encrypt the name, description, tags, pin, custom labels and values, private notes, expiry, search preferences, usage count and score. Expiry belongs inside the payload. Deletion time must support retention cleanup while locked.

Decrypt only in unlocked memory. Keep secret plaintext out of persistent indexes, ordinary exports, logs, error details and crash reports. Never expose secret metadata, matches, suggestions, counts or ranks while locked. Apply this rule to navigation history, cached previews and Trash.

## Lock transitions

The rounded-square Vault control starts setup, unlocks or locks directly according to state. Show the current state and next action in its icon and tooltip. Provide **Lock now** in Security and Ctrl/Cmd+Shift+L throughout the app.

Start locked on launch and restart. Lock on quit, manual request, inactivity and enabled sleep or minimize events. Count deliberate app input as activity. Rendering, background work and timer updates cannot extend a session. Use elapsed time for inactivity. Recheck on resume before presenting sensitive views.

At 60 seconds remaining, show one discreet inline warning beside editor status if any secret draft is dirty. Show it immediately if changes begin later. Include inactive drafts. Avoid focus changes. Remove it when the risk ends. Explain that saving or continuing work prevents loss. Never delay a lock for confirmation. On lock:

1. Invalidate pending vault work and clear decrypted data, selection, reveal state, sensitive filters and secret drafts, including drafts on inactive type tabs.
2. Close secret details and return to safe results or the unlock prompt. Preserve unrelated work. Inform the user if an unsaved secret draft was discarded.
3. Clear the owned clipboard value under the rule below. Remove the timer. Unlocking must not resurrect discarded drafts.

Give one discreet, accessible notice when automatic lock interrupts work. Use the most specific applicable message. Never include item names, counts or query text.

| Interrupted work | Notice and destination |
| --- | --- |
| Reading or previewing a secret | “Vault locked.” Close the document and restore safe results. |
| Active dirty secret | “Vault locked. Unsaved secret changes were discarded.” Return to safe results or a remaining ordinary draft. |
| Editing another type with a dirty secret draft | “Vault locked. The unsaved secret draft was discarded.” Keep the current editor, caret and draft. |
| Searching unlocked secret fields | “Vault locked. Secret search is unavailable.” Refresh accessible results. Preserve a restricted scope behind Unlock. |

Prioritize draft loss over a reading notice. Apply search feedback to an explicitly secret-scoped search or one using unlocked secret fields regardless of matches.

## Reveal and copy

Mask values on cards permanently. Mask inputs and opened fields by default. A user can disable default masking for opened Preview and item views. Allow independent reveal, hide and copy for each value. Apply these rules in priority order.

1. Lock removes sensitive content immediately.
2. Application deactivation or minimization conceals all values and cancels reveals, even with default masking off. Returning keeps them concealed. Moving focus between fields inside Stash does not cancel a reveal.
3. A temporary reveal ends at its own deadline, item change or view closure. Hiding a field ends its timer.
4. Apply the default only on a fresh authorized Preview or full-page open. After deactivation require explicit Reveal or a new open. Editors always start masked.

Never automatically announce a value.

Copy the complete value even when masked. Protect recovery-key copies exactly like secret values. Clear on timeout, lock or shutdown, whichever occurs first. Apply the timeout during setup even before the vault exists. Clear only if the clipboard still contains the Stash copy. Track clipboard ownership and copy generation. A later copy supersedes the previous timer, even if the text is identical. Never overwrite unrelated clipboard content.
