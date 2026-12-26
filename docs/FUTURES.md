# Stash deferred features (post-v1)

[Requirements](REQUIREMENTS.md) · [Desktop design](DESIGN.md)

This document records features and design details intentionally deferred from **v1 (MVP)** to keep the initial implementation focused and easy to evolve. Deferred items remain planned for future versions rather than permanently excluded; keep v1 boundaries easy to swap when these return.

---

## Master password authentication

Deferred in favor of a simple 4-digit PIN for v1 (see [Vault](requirements/vault.md)).

- **Setup:** Master password and confirmation fields with reveal controls and strength feedback, stating that loss of both the password and recovery key makes secrets unrecoverable.
- **Settings > Security:** `Change master password` requiring current master password re-authentication.
- **Sensitive actions:** Fresh master-password authentication before ordinary password changes, recovery key viewing/regeneration, and plaintext secret export.
- **Strong offline KDF threat model:** Once a high-entropy master password replaces the 4-digit PIN, Argon2id with benchmarked parameters protecting the wrapped vault key (DEK) and XChaCha20-Poly1305 payloads provides strong offline brute-force resistance as well as local confidentiality.

## Recovery key and recovery flow

Deferred in favor of minimal PIN-only setup/unlock for v1.

- **Two-step provisional setup:**
  1. Collect and confirm the master password.
  2. Generate and display a one-time recovery key with **Copy** and **Save to file**, requiring acknowledgment of safe storage before completing setup, opening the vault, and resuming the initiating action.
  - Keep setup provisional through acknowledgment and commit the vault and its credentials together. Cancellation, interrupted setup, or failed commit leaves no configured vault or usable provisional key, clears temporary data and owned clipboard copies, explains that any file saved before cancellation is invalid, and restores the initiating safe view.
- **Unlock integration:** **Use recovery key** action inside the Unlock dialog.
- **Recovery flow:** Verify the current recovery key, set and confirm a new master password, rewrap the vault key without losing items, generate and display a replacement recovery key (step 2 with storage acknowledgment), and atomically install the new credentials while invalidating the old recovery key in the active vault. A successful recovery consumes the key exactly once. Cancellation or failure preserves the prior credentials and invalidates the proposed replacement key; previously created snapshots retain their own credentials.
- **Settings > Security controls:** **Show recovery key** and **Regenerate recovery key** requiring fresh authentication.
- **Clipboard protection:** Protect recovery-key copies identically to secret values (timeout, lock, shutdown, ownership/generation tracking), including during setup before the vault exists.
- **Help & acceptance coverage:** Restore recovery documentation in Help and acceptance tests for setup cancellation after copying the key, recovery cancellation/failure/consumption/replacement, recovery-key clipboard clearing, and keyboard/screen-reader recovery flows.

### Open questions to resolve before implementing recovery

1. **One-time display vs. Show recovery key:** Prior drafts specified both a *"one-time recovery key"* and a later **Show recovery key** control. A true show-once key cannot be displayed again later; supporting **Show recovery key** requires storing a reversible encrypted copy inside the vault database. Pick one model explicitly before coding.
2. **Credential invalidation vs. DEK rewrapping:** Rewrapping the same DEK only removes the old slot from the active database row. Anyone holding an earlier backup, snapshot, or unvacuumed WAL/freelist page retains the old wrapped DEK and can decrypt the payloads. Decide whether recovery/regeneration rotates the DEK and re-encrypts every secret payload (plus WAL checkpoint/`VACUUM`) or explicitly scopes revocation to the active database UI.

## In-app destructive vault reset

Deferred to keep v1 minimal.

- Revisit alongside recovery as an explicit destructive action (permanently deleting all secret rows while preserving notes and snippets, with clear confirmation and safe default focus) if users need an in-app path out of a forgotten credential state.

## Secret export (encrypted bundles and plaintext)

All secret export is deferred from v1 (ordinary Note and Snippet export remains in v1; see [Data lifecycle](requirements/lifecycle.md#backup-and-portability)).

- **Encrypted secret bundle (default):** Export secrets as a password- or key-protected encrypted bundle by default, with tamper/wrong-credential verification and defined import support.
- **Plaintext secret export:** Separate from ordinary export, requiring explicit selection, a warning, and fresh re-authentication.

### Open question to resolve before implementing secret export

1. **"Key-protected" bundle vs. scope exclusion:** Prior drafts referenced a *"password- or key-protected encrypted bundle"* while [Requirements](REQUIREMENTS.md#scope-limits) excludes *"key-file management."* Clarify whether "key-protected" means a one-off export passphrase, a recovery key, or a standalone key file before shipping encrypted export.

## Parallel multi-draft creation sessions and Secret Cancel

Deferred in favor of a single active draft with a dirty type-switcher guard and uniform **Back** control (see [Items and writes](requirements/items.md) and [Editor](design/editor.md)).

- **Parallel multi-draft creation sessions:** Keeping separate Note, Snippet, and Secret drafts simultaneously in memory across type-tab switches.
- **Inactive-tab secret draft tracking:** Hidden 60-second lock warning and cross-type lock notice (*"Vault locked. The unsaved secret draft was discarded."*) for background secret drafts.
- **Session draft switcher / "unsaved drafts" pill UI:** Navigating back to outstanding unsaved drafts after saving via **Keep editing**.
- **Content conversion between types:** e.g., one-click Note ↔ Snippet conversion preserving title, body, tags, and description.
- **Separate Secret `Cancel` button:** Unified under **Back** for all three types in v1.
