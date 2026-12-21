# Vault

[Requirements](../REQUIREMENTS.md) · [Security preferences](../design/preferences.md#security) · [Timer geometry](../design/material.md#vault-perimeter)

## Setup and recovery

The vault protects secrets separately from notes and snippets. Defer setup until the user invokes Vault, selects Secret for creation or filtering, or accesses an unconfigured vault setting. Use a focused two-step dialog.

1. Ask for a master password and confirmation. Provide reveal controls and strength feedback. State that loss of both the password and recovery key makes the secrets unrecoverable.
2. Generate the recovery key. Provide Copy and Save to file. Require acknowledgment of safe storage before completing setup. Open the vault and resume the initiating action.

Show a compact centered unlock dialog over the current workspace. Include a lock icon, **Unlock vault**, a focused masked password field, Reveal, Unlock, Use recovery key and Cancel. Enter submits. Escape cancels. Failure keeps the dialog usable. Cancellation restores the preceding safe state and non-secret drafts. Success resumes the initiating action.

Recovery permits a new master password and rewrapping of the vault key without losing items. Require the current master password again for ordinary password changes, viewing or regenerating the recovery key, and plaintext secret export. Regeneration invalidates the former recovery key for the active vault. Normal viewing and copying while unlocked need no further prompt.

## Storage boundary

Use Argon2id with benchmarked parameters for password-based key derivation. Store the salt and KDF parameters. Support separate password and recovery access to the vault key. Encrypt each secret payload with authenticated encryption. Prefer XChaCha20-Poly1305.

Limit plaintext secret row data to ID, type, lifecycle timestamps and deletion state. Encrypt the name, description, tags, pin, custom labels and values, private notes, expiry, search preferences, usage count and score. Expiry belongs inside the payload. Deletion time must support retention cleanup while locked.

Decrypt only in unlocked memory. Keep secret plaintext out of persistent indexes, ordinary exports, logs, error details and crash reports. Never expose secret metadata, matches, suggestions, counts or ranks while locked. Apply this rule to navigation history, cached previews and Trash.

## Lock transitions

The rounded-square Vault control starts setup, unlocks or locks directly according to state. Show the current state and next action in its icon and tooltip. Provide **Lock now** in Security and Ctrl/Cmd+Shift+L throughout the app.

Start locked on launch and restart. Lock on quit, manual request, inactivity and enabled sleep or minimize events. Count deliberate app input as activity. Rendering, background work and timer updates cannot extend a session. Use elapsed time for inactivity. Recheck on resume before presenting sensitive views.

With unsaved secret edits, show an inline warning during the final 60 seconds. Explain that saving or continuing work prevents loss. Never delay a lock for confirmation. On lock:

1. Invalidate pending vault work and clear decrypted data, selection, reveal state, sensitive filters and secret drafts, including drafts on inactive type tabs.
2. Close secret details and return to safe results or the unlock prompt. Preserve unrelated work. Inform the user if an unsaved secret draft was discarded.
3. Clear the owned clipboard value under the rule below. Remove the timer. Unlocking must not resurrect discarded drafts.

## Reveal and copy

Mask values on cards permanently. Mask inputs and opened fields by default. A user can disable default masking for opened Preview and item views. Allow independent reveal, hide and copy for each value. Temporary reveals end at the configured duration, selection change, focus loss, preview closure or lock, whichever comes first. Apply the user's default again on a new authorized view. Never automatically announce a value.

Copy the complete value even when masked. Clear a copied secret at timeout or lock, whichever occurs first. Clear only if the clipboard still contains the Stash copy. A later copy supersedes the previous timer. Never overwrite unrelated clipboard content.
