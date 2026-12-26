# Vault storage

[Database](../DATABASE.md) · [Vault behavior](../requirements/vault.md) · [Security acceptance](../requirements/acceptance/security.md)

## Credentials

On explicit setup derive a wrapping key with Argon2id, a random salt and recorded parameters. Preserve leading PIN zeros. Wrap a random data key with authenticated encryption. Commit the complete credential row atomically. Cancellation or failure leaves the vault unconfigured. Clear temporary buffers on every exit.

Validate envelope versions, lengths and bounded KDF costs before allocating memory, including after restore. Calibrate costs against target devices. On unlock authenticate the wrapped key before admitting a session. Follow the [cooldown and PIN change contract](../requirements/vault.md#setup-and-unlock). Rewrap the same key under a fresh salt and nonce in one transaction. Older snapshots retain their own credentials.

The four-digit PIN provides limited local privacy. Keep credential verification replaceable independently of payload storage. In-app cooldown cannot protect a copied database against offline guessing.

## Payload

Use a versioned, length-checked envelope with XChaCha20-Poly1305, a fresh random nonce for every encryption and associated data binding purpose, version and stable record ID. Keep mutable deletion state outside the authenticated payload so locked retention can operate. Validate decrypted data before use. On authentication failure fail the affected operation without revealing contents or overwriting the record.

Follow the [plaintext allowlist](../requirements/vault.md#storage-boundary). Encrypt the content revision alongside all private fields. Encode label/value rows as an ordered sequence, preserving repeated labels and exact values. Keep notes, expiry and their two flags independent. Build only eligible search tokens in authorized memory. Values never participate in search. Secret tags, ranking metadata and search data stay outside ordinary SQLite tables, temp tables and FTS.

## Lock races

1. Issue a new generation on each unlock. Scope keys, draft, results and sensitive work to that generation. Run expensive derivation away from input handling and reject late unlock completions after cancellation.
2. Serialize secret commit authorization with revocation. If lock wins, roll back uncommitted work. If commit wins, retain the durable change and suppress any late sensitive response. A check performed only when a command enters the queue leaves a race.
3. On lock immediately detach the session, cancel work, discard secret drafts and Undo actions, zeroize owned keys and buffers and invalidate merged orders. Apply [lock-time filter rules](../requirements/retrieval.md#stackable-filters) across history and suggestions. Clear only the [owned clipboard generation](../requirements/vault.md#reveal-and-copy). Reopening never revives an old session.

## Verify

Run security acceptance with unique markers in every secret field. Search database, WAL, temporary files, snapshots, exports, logs, traces and errors for plaintext markers. Use redacted diagnostics without bound parameters or decrypted values. Test tampered ciphertext, swapped payloads, interrupted rewrap, both commit/lock orders and lock followed by immediate unlock. Confirm ordinary reads still work. Zeroization and marker scans cannot guarantee removal from OS snapshots or crash dumps.
