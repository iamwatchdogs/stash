# Vault storage

[Database](../DATABASE.md) · [Vault behavior](../requirements/vault.md) · [Security acceptance](../requirements/acceptance/security.md) · [Schema](schema.md#protected-and-application-records) · [Runtime](runtime.md#ownership)

Use the [lab results](evidence.md) for calibration. The proposed v1 envelope and session protocol extend the synthetic prototype at `cc50470`. Verify them against the product acceptance scenarios before release.

## Credentials

### PIN flows

- **Setup (deferred on demand).** Defer creation until the user invokes Vault, chooses Secret for creation or filtering, or opens an unconfigured vault setting. Run the dirty Note/Snippet [type-switch guard](../requirements/items.md#leaving-or-continuing-a-session) before opening setup. Accept exactly four ASCII digits (`0`–`9`), preserving leading zeros, plus matching confirmation. State that recovery is [deferred post-v1](../FUTURES.md). Derive the KEK off the UI and DB writer threads, generate a fresh 32-byte random data-encryption key (DEK), wrap it with authenticated encryption, and insert the singleton `vault` row in one transaction. Cancellation, interruption, or write failure leaves zero `vault` rows and clears temporary buffers. Success opens a new unlocked session and resumes the initiating action.
- **Unlock.** Present a compact masked 4-digit PIN dialog (Enter submits, Escape cancels). Validate bounds on the stored `vault` row before allocating Argon2id memory. Derive the KEK off the input thread, authenticate and unwrap the DEK, and admit a new session only after tag verification succeeds. Reject wrong PINs without exposing stored bytes or changing the row. Cancellation restores the preceding safe view (or the post-Save/post-Discard fallback after a dirty type switch).
- **Cooldown (Design proposal v1).** After repeated failed unlock attempts, apply a lightweight in-app cooldown (for example, progressive delay starting after 5 consecutive failures, reset on success, never locking out the dialog permanently or destroying data). Keep the dialog usable and cancellable during cooldown. Lab `cc50470` did not implement cooldown; measure UX timing during implementation.
- **Change PIN.** Require verifying the current 4-digit PIN before accepting and confirming a new 4-digit PIN. Derive a new KEK from the new PIN with a fresh random salt, rewrap the *same* 32-byte DEK with a fresh nonce, and replace the singleton `vault` row in one transaction without re-encrypting `secrets` rows. Cancellation, wrong current PIN, or write failure leaves the prior `vault` row intact. Previously created backups retain their own credential rows.
- **Threat model and replaceability.** Four digits have 10,000 combinations: v1 encryption keeps secrets out of plaintext SQLite, WAL, indexes, logs, exports, and crash dumps, and provides casual local privacy only. In-app cooldown cannot stop offline guessing against a copied database or backup. Isolate PIN verification and key wrapping behind a credential-provider boundary so a future [master password and recovery key](../FUTURES.md) can replace PIN wrapping without changing `secrets.payload`.

### Credential envelope

`vault` stores zero or one row. The [schema](schema.md#protected-and-application-records) names its key `singleton`. Its fixed value supplies the credential slot ID used in the wrap AAD.

| Field | Measured (lab `cc50470`) | Design proposal (v1) |
| --- | --- | --- |
| Row identity | `singleton = 1` | `singleton = 1` |
| Format version | Implicit (single lab format) | Integer `envelope_version` (start at `1`; reject unknown versions) |
| KDF algorithm | Hardcoded Argon2id `v0x13` | Integer or allowlisted text `kdf_alg` (`argon2id_v13`) |
| KDF parameters | Hardcoded `19 * 1024` KiB, `2` passes, `1` lane | Stored positive integers `kdf_memory_kib`, `kdf_iterations`, `kdf_lanes` |
| Salt | `16` random bytes (`OsRng`) | `salt` blob, `16` random bytes (`OsRng`) in v1; require length in `[16, 64]` |
| AEAD algorithm | Hardcoded `XChaCha20-Poly1305` | Allowlisted `wrap_alg` (`xchacha20poly1305`) |
| Wrapped DEK | `72`-byte blob (`24`-byte nonce `\|\|` `32`-byte DEK ct `\|\|` `16`-byte tag) | `wrapped_key` blob containing `24`-byte nonce `\|\|` `32`-byte ct `\|\|` `16`-byte tag (`72` bytes exact for `xchacha20poly1305`) |
| Wrap AAD | Fixed `b"lab/v1/vault-key"` | Domain-separated bytes binding `("stash-vault-wrap", envelope_version, slot_id=1, kdf_alg, kdf_memory_kib, kdf_iterations, kdf_lanes, wrap_alg)` |

Before allocating Argon2id memory—on unlock, Change PIN, migration, and **backup restore validation**—validate:

1. Row count is 0 or 1. If present, the row has `singleton = 1`.
2. `envelope_version`, `kdf_alg`, and `wrap_alg` are supported allowlisted values.
3. `salt` and `wrapped_key` byte lengths match the algorithm's exact requirement (or bounded range for future schemes).
4. KDF parameters are positive and within hard compile-time bounds (proposed initial v1 cap: `kdf_memory_kib` in `[8 * 1024, 256 * 1024]`, `kdf_iterations` in `[1, 16]`, `kdf_lanes` in `[1, 8]`). Reject crafted backups claiming excessive memory or passes before calling Argon2id.

Hold PIN bytes, derived KEKs, and unwrapped DEKs in `Zeroizing` / `ZeroizeOnDrop` buffers and clear temporary buffers on every exit path (success, wrong PIN, cancellation, error).

### Argon2id calibration

**Measured (lab `cc50470`):** Argon2id (`Algorithm::Argon2id`, `Version::V0x13`), `19 * 1024` KiB (`19 MiB`), `2` iterations, `1` lane, `32`-byte output, `16`-byte salt. Unlock p95 (`n = 3` per cell) across the 10 measured CI cells:

| Cell | Unlock p95 ms | Cell | Unlock p95 ms |
| --- | ---: | --- | ---: |
| `windows-arm64-default` | 18.56 | `linux-x64-forge` | 21.03 |
| `macos-arm64-default` | 20.88 | `linux-arm64-default` | 21.79 |
| `windows-x64-forge` | 22.43 | `linux-arm64-forge` | 23.63 |
| `linux-x64-default` | 23.78 | `windows-x64-default` | 24.93 |
| `macos-arm64-forge` | 25.51 | `macos-intel-default` | 32.90 |

The initial Apple Silicon development run measured `19.9 ms` slowest of three trials.

**Design proposal (v1):** Start with `19 MiB / 2 / 1` as the v1 baseline, then recalibrate on low-end target macOS, Windows, and Linux hardware before release (target responsive unlock well below typical modal hesitation while keeping memory inside the app budget in [Resource budgets](../REQUIREMENTS.md#resource-budgets)). Because parameters are persisted per `vault` row, tuning defaults for new vaults or rewrapping during Change PIN preserves backward compatibility with existing vaults and backups. Always run Argon2id off the UI/input thread and off the SQLite writer thread so ordinary reads and edits stay responsive.

## Payload

### XChaCha20-Poly1305 envelope

Use `XChaCha20-Poly1305` (32-byte key, 24-byte random CSPRNG nonce via `OsRng`, 16-byte Poly1305 tag) for every secret payload encryption. Generate a fresh 24-byte nonce on **every** insert, edit, pin toggle, usage-count update, or restore re-encryption. The 192-bit nonce makes independent random draws safe without persisting a nonce counter.

- **Measured (lab `cc50470`):** stored `nonce (24) || ciphertext || tag (16)` (minimum `40` bytes), AAD = `id.to_le_bytes()`, inner plaintext byte `0x01` followed by UTF-8 JSON (`SecretRecord`), checking `record.created == row.created_at` after decrypt.
- **Design proposal (v1):** store `version (1 byte) || nonce (24 bytes) || ciphertext || tag (16 bytes)` (minimum `41` bytes), with AAD binding `("stash-secret-payload", version, record_id_le_bytes)` so moving a blob to another `secrets.id` or reusing a wrap blob fails authentication. Reject unknown version bytes or truncated lengths before invoking the AEAD.

On decryption:

1. Authenticate the tag **before** parsing or deserializing plaintext bytes.
2. Validate decoded structure (required nonblank name, complete ordered rows, valid `revision >= 1`, `updated_at >= created_at`, `created_at == secrets.created_at`, valid flags, valid optional expiry) before exposing any field.
3. On authentication or validation failure, fail only the affected operation with a safe redacted error. Never emit partial plaintext bytes and never overwrite the stored ciphertext.

### Storage allowlist and encrypted fields

Follow the [storage boundary](../requirements/vault.md#storage-boundary) strictly. Every secret property outside the retention allowlist lives exclusively inside `secrets.payload`.

| Location | Fields | Notes |
| --- | --- | --- |
| Plaintext `secrets` columns | `id` (`INTEGER PRIMARY KEY`), `created_at` (`INTEGER NOT NULL`), `deleted_at` (`INTEGER NULL`), `payload` (`BLOB NOT NULL`) | Table membership implies type `secret`. `deleted_at` stays outside the AEAD payload so retention cleanup and Trash deadline indexing work while locked without decrypting or invalidating ciphertext. `created_at` is cross-checked against the decrypted copy. |
| Encrypted inside `secrets.payload` | `name` (title), `description`, `tags` (ordered or canonical list of strings), `pinned` (bool), `rows` (ordered label/value sequence), `private_notes` (optional string), `search_private_notes` (bool), `expires_at` (optional UTC ms), `search_expiry` (bool), `updated_at` (UTC ms), `usage_count` (unsigned int), `revision` (integer `>= 1`), `created_at` (cross-check copy) | Never store `frequency_score` anywhere in SQLite or payload; compute it dynamically in unlocked memory per [frequency ranking](../requirements/retrieval.md#frequency-ranking). |
| Unlocked memory only | `secret_meta` (ranking projection), secret-only tag names/counts, decrypted search tokens, merged `cached_order`, active secret draft, reveal timers | Never write secret tags, ranking metadata, search tokens, or excerpts into ordinary SQLite tables, `TEMP` tables, `item_fts`, `tags`, `item_tags`, `settings`, or disk-backed caches. |

`secrets.updated_at`, `secrets.usage_count`, and `secrets.revision` do not exist as plaintext SQLite columns.

### Ordered secret fields and private search

- Encode label/value rows as an ordered array (`[{ row_id, label, value }, ...]`), never as a key-value map. Repeated labels stay distinct and in user order.
- Trim labels on save; preserve exact `value` text verbatim (including leading/trailing whitespace and line breaks). Ignore a row only when both label and value are empty; reject any row with only one side populated and reject blank/whitespace-only names before sealing (per [item validation](../requirements/items.md#stored-fields)).
- Assign a stable in-record `row_id` (design proposal v1) or deterministic positional index so reveal, copy, and row-removal controls address the right row even with duplicate labels.
- Keep `private_notes` and `expires_at` separate from `description`, each with its own boolean search flag (`search_private_notes`, `search_expiry`) defaulting to `false`.
- Build private search tokens **only** in authorized unlocked memory using the same Rust tokenizer as ordinary search ([retrieval](retrieval.md#search)):
  - Always eligible when unlocked: `name`, `tags`, `description`, and row `label`s.
  - Conditionally eligible: `private_notes` only when `search_private_notes == true`; `expires_at` formatted as local `YYYY-MM-DD HH:mm` only when `search_expiry == true`.
  - **Never searchable:** secret `value`s. Never excerpt `private_notes` or secret values.
- Explicit `Expiry` filtering evaluates expiry status (`Expired` includes the exact deadline, `Upcoming` is strictly future, `No expiry` is `None`) independently of `search_expiry`. Expiry is informational only: no deletion and no OS reminder.

## Lock races

### Vault state machine

```mermaid
stateDiagram-v2
    [*] --> Unconfigured: no vault row
    [*] --> Locked: vault row exists (always start locked)
    Unconfigured --> SetupInProgress: user invokes setup / Secret
    SetupInProgress --> Unlocked: atomic commit + new session
    SetupInProgress --> Unconfigured: cancel / error / crash
    Locked --> UnlockInProgress: PIN submitted (not in cooldown)
    UnlockInProgress --> Unlocked: AEAD unwrap ok + new session
    UnlockInProgress --> Locked: wrong PIN / cancel / lock / timeout
    Unlocked --> ChangePinInProgress: Change PIN started
    ChangePinInProgress --> Unlocked: atomic rewrap / cancel / wrong PIN / error
    Unlocked --> Locked: Lock now / idle / sleep / minimize-lock / quit
    ChangePinInProgress --> Locked: forced lock / idle / sleep / quit
    Locked --> Shutdown: quit
    Unlocked --> Shutdown: quit
```

| Event | State change | Required side effect |
| --- | --- | --- |
| App launch / restart / restore reopen | Always `Locked` (if configured) or `Unconfigured` | Never persist an unlocked session across restarts or replacement. |
| App deactivation or minimize (minimize lock **off**) | Stays `Unlocked` | Conceal all revealed values immediately and cancel reveal timers even when default masking is off; require explicit Reveal or a fresh open on return ([reveal rules](../requirements/vault.md#reveal-and-copy)). |
| Manual lock, inactivity timeout, sleep (when enabled), minimize (when enabled) | `Unlocked` / `ChangePinInProgress` → `Locked` | Run the lock transition sequence below immediately. Use monotonic elapsed time; only deliberate app input extends inactivity. Rendering, background tasks, and timer ticks never extend it. Recheck on resume before displaying any sensitive view. |
| 60s before inactivity lock | Stays `Unlocked` | Show one discreet inline warning beside editor status if the active secret draft is dirty (or immediately if edited inside the final 60s). Do not steal focus. Never delay lock for confirmation. |
| Quit | Any → `Locked` → `Shutdown` | After draft resolution succeeds (or is discarded), lock, clear sensitive memory and owned clipboard, finish/roll back writes, close handles. |

### Lock transition sequence

1. **Issue a new generation on every unlock.** Scope the DEK, active secret draft, `secret_meta`, search/tag/detail results, Undo tokens, and in-flight sensitive tasks to that monotonically increasing `vault_session_id`. Run Argon2id derivation off the input path and reject any late completion whose session/attempt token was cancelled or superseded.
2. **Serialize secret commit authorization with revocation.** Acquire the shared session-state gate inside the write transaction boundary (not merely when the command enters the worker queue). If lock wins before authorization completes, roll back uncommitted work and zeroize temporary plaintext. If commit wins, retain the durable encrypted row and suppress any late sensitive UI response.
3. **Execute immediate lock revocation (outside the worker queue):**
   - Detach the active `vault_session_id` and mark it revoked immediately so queued/running commands observe revocation without waiting behind slow DB work.
   - Cancel pending KDF, search, detail, Preview, tag-lookup, and Empty Trash confirmation work.
   - Discard the active secret draft (and any pending secret-draft decision) and revoke all visible and queued secret Undo actions.
   - Zeroize owned DEK, derived buffers, decrypted records, and `secret_meta`; invalidate merged `cached_order`.
   - Apply the [two-layer lock-time filter rules](../requirements/retrieval.md#stackable-filters) across in-memory view, saved workspace state, Back history, filter counts, and suggestions (secret-only tag redirect takes strict precedence over `Type = [Secrets]`, `Expiry`, and mixed `Type`).
   - Close secret details, remove the vault timer, and emit one discreet accessible toast following priority (`draft loss > reading/preview > secret search > "Vault locked."`, excluding quit, zero metadata leaked).
   - Clear only the owned clipboard generation (below). Reopening later increments `vault_session_id` and never revives an old session, draft, Undo token, or pending callback.

### Race serialization matrix

| Concurrent race | Serialization point | Required outcome |
| --- | --- | --- |
| Late unlock finishes after cancel, close, lock, or quit | Unlock attempt token + current state check before installing DEK | Reject completion, zeroize derived KEK and unwrapped DEK, remain `Locked`. |
| Secret save/edit vs. lock | Session gate checked at commit authorization inside write path (never enqueue-only) | Lock first → rollback, draft discarded, no DB write. Commit first → durable row kept, suppress late UI confirmation/selection/cache update. |
| Counted copy usage update vs. content edit vs. lock | Serialize read-modify-encrypt against latest committed ciphertext inside worker | Merge latest live `usage_count` before re-sealing so edits never overwrite a newer count. If lock wins, rollback usage write without undoing the completed clipboard copy; report persistence failure safely. |
| Search, Preview fetch, or tag lookup vs. lock | Check `db_generation`, `view_request_generation`, and `vault_session_id` before publishing | Drop results—including empty results, counts, and suggestions—if revoked. |
| Lock followed immediately by unlock | Strictly monotonic `vault_session_id` (never a boolean flag) | Old session callbacks, Undo tokens, drafts, and queued writes fail token comparison against the new session. |
| Lock during **Empty Trash** confirmation | Check `vault_session_id` inside confirmation UI and inside delete transaction | Dismiss confirmation without deleting anything; require fresh unlock and new confirmation. |
| Lock during **Change PIN** | Same session gate + atomic singleton row update | Roll back uncommitted rewrap; zeroize new PIN/KEK buffers; keep prior `vault` row. If rewrap already committed, keep new PIN and lock normally. |

## Clipboard and reveal boundary

- **Copy semantics.** Copy the complete secret value even while masked. Never automatically announce a secret value to assistive technology.
- **Ownership token (Design proposal v1).** Record `(copy_generation, comparison_digest_or_zeroized_copy)` in memory when Stash writes to the OS clipboard (avoid persisting copied values to disk or logs; wipe any in-memory comparison buffer on clear/lock/quit).
- **Supersede rule.** Each copy increments `copy_generation` and replaces the previous clear timer, even when copying identical text. Timer A checks `current_generation == A` and does nothing if B superseded it.
- **Clear triggers.** Clear on timeout (`15`, `30` default, `60`, or `120` seconds per [Security preferences](../design/preferences.md#security)), vault lock, or shutdown—whichever occurs first.
- **External replacement.** Before clearing, read the current clipboard content and compare against the owned copy; if the user copied unrelated text externally, leave the clipboard untouched and drop ownership.
- **Reveal separation.** Temporary reveal (`10`, `15` default, or `30` seconds) affects only the opened field display; hiding a field cancels its timer. Application deactivation or minimization conceals all values immediately without waiting for the clipboard timer.
- **Failure handling.** If the OS clipboard is temporarily busy/unavailable on clear, retry briefly without looping indefinitely and surface a safe non-leaking notice rather than crashing or logging clipboard contents.

## Deletion hygiene and residue evidence

**Measured (lab `cc50470`):** Across all `10` measured CI cells, raw byte scans for a deleted *ordinary* canary reported identical hit counts `(after_delete, after_checkpoint, after_fts_optimize, after_vacuum)`:

| Lab variant | Journal / `secure_delete` | After delete | After checkpoint | After FTS `optimize` | After `VACUUM` | `save` p95 ratio vs. cell baseline |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `baseline` | WAL / `OFF` | 7 | 4 | 4 | 0 | 1.00× |
| `secure` | WAL / `ON` | 5 | 2 | 0 | 0 | 1.02× (0.11–14.71×) |
| `rollback` | Rollback / `OFF` | 4 | 4 | 4 | 0 | 3.21× (0.20–13.85×) |

On the local Apple M2 run (`10,000` rows, `reps = 100`), `secure` `save` p95 was `157.04 µs` vs. `baseline` `165.00 µs` (`db_bytes` ratio `1.00×` on all cells). Secret marker scans passed across all lab variants because secret plaintext is encrypted before entering SQLite.

**Hygiene limits (apply to v1 docs and claims):**

- Keep `PRAGMA secure_delete=ON` enabled ([runtime](runtime.md#open-and-migrate)) as **best-effort defense** only—never claim forensic erasure.
- `secure_delete=ON` cannot erase historical bytes (ordinary plaintext or old secret ciphertext) remaining in pre-checkpoint WAL frames, older backups or exports, APFS/NTFS/ext4/ZFS filesystem snapshots, SSD wear leveling/TRIM internals, OS swap/pagefile, hibernation images, crash/core dumps, or allocator/UI string copies outside Rust `Zeroizing` ownership.
- **Redacted diagnostics.** Errors, logs, traces, and copied technical details must omit bound SQL parameters, decrypted payloads, PINs, KEKs, DEKs, clipboard values, private paths, and query text. Use structured error codes and counts (mirroring the lab's redacted `Debug` implementation on `SecretRecord`).

## Verify

Run [security acceptance](../requirements/acceptance/security.md) on disposable databases with unique synthetic markers in every secret field (name, description, tag, label, value, private notes, expiry):

1. Exercise deferred PIN setup (cancel from clean and dirty Note drafts, leading zeros, mismatch, Reveal toggle), unlock cooldown, and Change PIN (wrong current PIN, cancel, forced write failure, successful rewrap preserving items and rejecting old PIN).
2. Feed malformed/crafted `vault` rows (unknown version, bad algorithm, short/long salt or wrapped blob, excessive `kdf_memory_kib` / `kdf_iterations` / `kdf_lanes`) to unlock and backup restore; assert rejection *before* Argon2id allocation.
3. Verify tampered ciphertext, truncated blob, wrong version byte, swapped `secrets.payload` between two IDs, and mismatched `created_at` fail without partial plaintext or overwriting stored ciphertext.
4. Test repeated labels, leading/trailing whitespace and newlines in values, incomplete-row rejection, all four `(search_private_notes, search_expiry)` flag combinations, zero matches for secret values, and absence of `frequency_score`, `updated_at`, and `usage_count` plaintext columns.
5. Exercise every race in the matrix: late unlock after cancel/lock, both secret commit/lock orders, usage copy interleaved with edit and lock, delayed search/Preview/tag lookup across lock, lock followed by immediate unlock, lock during Empty Trash confirmation, and lock during Change PIN. Confirm ordinary reads stay unaffected.
6. Test clipboard copy A → copy B (distinct and identical text), external replacement, timeout, lock, and quit. Confirm only the active owned generation clears.
7. Search database, WAL, temp files, snapshots, ordinary exports, logs, traces, and error outputs for all plaintext markers. Confirm zero hits while noting the OS/snapshot/crash-dump limits above.
