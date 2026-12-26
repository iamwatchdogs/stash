# Vault storage

[Database](../DATABASE.md) · [Vault behavior](../requirements/vault.md) · [Security acceptance](../requirements/acceptance/security.md) · [Schema](schema.md#protected-and-application-records) · [Runtime](runtime.md#ownership) · [Measurements](evidence.md#vault-measurements)

All formats and bounds below are the v1 production contract. Do not expose secret plaintext outside authorized unlocked memory.

## Credentials

### PIN flows

- **Setup (deferred on demand).** Defer creation until the user invokes Vault, chooses Secret for creation or filtering, or opens an unconfigured vault setting. Run the dirty Note/Snippet [type-switch guard](../requirements/items.md#leaving-or-continuing-a-session) before opening setup. Require exactly 4 ASCII digits (`b'0'..=b'9'`), preserving leading zeros, plus matching confirmation. State that recovery is [deferred post-v1](../FUTURES.md). Derive the KEK off the UI and SQLite writer threads, generate a fresh 32-byte DEK (`OsRng`), wrap it with authenticated encryption, and insert the singleton `vault` row in one transaction. Cancel, interruption, or write failure leaves zero `vault` rows and zeroizes temporary buffers. Success opens a new unlocked session and resumes the initiating action.
- **Unlock.** Show a compact masked 4-digit PIN dialog (Enter submits, Escape cancels). Validate every `vault` row bound before allocating Argon2id memory. Derive the KEK off the input thread, authenticate and unwrap the DEK, and admit a new session only after tag verification succeeds. Reject wrong PINs without exposing stored bytes or modifying the row. Cancel restores the preceding safe view (or the post-Save/post-Discard fallback after a dirty type switch).
- **Cooldown.** After repeated failed unlock attempts, apply a lightweight in-app cooldown (progressive delay starting after 5 consecutive failures, reset on success). Never lock out the dialog permanently or destroy data. Keep the dialog usable and cancellable during cooldown.
- **Change PIN.** Verify the current 4-digit PIN before accepting and confirming a new 4-digit PIN. Derive a new KEK from the new PIN with a fresh 16-byte `salt` (`OsRng`), rewrap the **same** 32-byte DEK with a fresh 24-byte `nonce` (`OsRng`), and update the singleton `vault` row in one transaction via `UPDATE vault SET ... WHERE singleton = 1` (never `INSERT OR REPLACE`) without re-encrypting `secrets` rows. Wrong current PIN, cancel, or write failure leaves the prior `vault` row intact. Existing backups retain their own credential rows.
- **Threat model and replaceability.** Four digits yield 10,000 combinations: v1 encryption keeps secrets out of plaintext SQLite, WAL, indexes, logs, exports, and crash dumps, providing casual local privacy only. In-app cooldown cannot resist offline guessing against a copied database or backup. Isolate PIN verification and key wrapping behind a credential-provider boundary so a future [master password and recovery key](../FUTURES.md) can replace PIN wrapping without changing `secrets.payload`.

### Credential envelope

`vault` holds `0` or `1` row. Validate every column below on unlock, Change PIN, migration, and backup restore **before** allocating Argon2id memory:

| Column | DDL type | v1 contract |
| --- | --- | --- |
| `singleton` | `INTEGER PRIMARY KEY` | Exact value `1` (`CHECK (singleton = 1)`) |
| `envelope_version` | `INTEGER NOT NULL` | Exact value `1`; reject any other value |
| `kdf_alg` | `TEXT NOT NULL` | Exact ASCII `'argon2id_v13'` |
| `wrap_alg` | `TEXT NOT NULL` | Exact ASCII `'xchacha20poly1305'` |
| `kdf_memory_kib` | `INTEGER NOT NULL` | `8192..=262144` (KiB); reject negative or out-of-range values before casting to `u32` |
| `kdf_iterations` | `INTEGER NOT NULL` | `1..=16`; reject negative or out-of-range values before casting to `u32` |
| `kdf_lanes` | `INTEGER NOT NULL` | `1..=8`; reject negative or out-of-range values before casting to `u32` |
| `salt` | `BLOB NOT NULL` | Exact `16` bytes (`OsRng`) |
| `wrapped_key` | `BLOB NOT NULL` | Exact `72` bytes: `nonce (24) \|\| ciphertext (32) \|\| tag (16)` |

Hold PIN bytes, derived KEKs, and unwrapped DEKs in `Zeroizing` / `ZeroizeOnDrop` buffers and zeroize on every exit path (success, wrong PIN, cancel, error).

#### `wrapped_key` binary layout (`72` bytes)

Use `XChaCha20-Poly1305` (32-byte KEK, 24-byte `OsRng` nonce, 16-byte Poly1305 tag):

| Byte offset | Length | Content |
| --- | ---: | --- |
| `0..24` | 24 | Random `nonce` (`OsRng`) |
| `24..56` | 32 | Ciphertext of the 32-byte random DEK (`OsRng`) |
| `56..72` | 16 | Poly1305 authentication tag over ciphertext and wrap AAD |

No inner version byte exists inside `wrapped_key`; `vault.envelope_version` versions the row and is bound by the wrap AAD.

#### Canonical encoding rules (shared by both AADs)

- `ascii(s)` = `u8(s.len()) || s.as_bytes()`, where `s` is ASCII and `1 <= s.len() <= 255`.
- `u8(n)` = 1-byte unsigned integer.
- `u32_le(n)` = 4-byte unsigned little-endian integer.
- `i64_le(n)` = 8-byte signed little-endian two's-complement integer (`n.to_le_bytes()`).
- Concatenate fields in listed order with no padding or delimiters.

#### Wrap AAD (v1)

```text
wrap_aad = ascii("stash-vault-wrap")
        || u32_le(envelope_version)
        || u32_le(singleton)
        || ascii(kdf_alg)
        || u32_le(kdf_memory_kib)
        || u32_le(kdf_iterations)
        || u32_le(kdf_lanes)
        || ascii(wrap_alg)
```

Synthetic fixture (`envelope_version = 1`, `singleton = 1`, `kdf_alg = "argon2id_v13"`, `kdf_memory_kib = 19456`, `kdf_iterations = 2`, `kdf_lanes = 1`, `wrap_alg = "xchacha20poly1305"`, length `68` bytes):

```text
10 73 74 61 73 68 2d 76 61 75 6c 74 2d 77 72 61
70 01 00 00 00 01 00 00 00 0c 61 72 67 6f 6e 32
69 64 5f 76 31 33 00 4c 00 00 02 00 00 00 01 00
00 00 11 78 63 68 61 63 68 61 32 30 70 6f 6c 79
31 33 30 35
```

Compact hex: `1073746173682d7661756c742d7772617001000000010000000c6172676f6e3269645f763133004c0000020000000100000011786368616368613230706f6c7931333035`

### Argon2id calibration

- **Algorithm:** `Algorithm::Argon2id`, `Version::V0x13` (`argon2id_v13`).
- **PIN input bytes:** exact 4 ASCII digit bytes (`b'0'..=b'9'`), preserving leading zeros (e.g., `"0427"` → `30 34 32 37`). Do not trim, strip zeros, or re-encode.
- **Salt:** exact 16 raw bytes of `vault.salt` (not Base64 or PHC text).
- **Output:** 32-byte KEK. No Argon2id secret key (`None`) and no Argon2id AD (`&[]`); parameter binding is enforced by the wrap AAD.
- **Default parameters:** start at `kdf_memory_kib = 19456` (`19 MiB`), `kdf_iterations = 2`, `kdf_lanes = 1`. Note `kdf_memory_kib >= 8 * kdf_lanes` holds across the entire allowed range (`8192 >= 64`).
- **Execution:** run Argon2id off both the UI/input thread and the SQLite writer thread so ordinary reads and edits stay responsive.
- **Tuning:** use [evidence.md#vault-measurements](evidence.md#vault-measurements) for unlock timing and recalibrate on low-end macOS, Windows, and Linux hardware within [Resource budgets](../REQUIREMENTS.md#resource-budgets). Because parameters are stored per `vault` row, tuning defaults for new vaults or rewraps preserves compatibility with existing vaults and backups.

## Payload

### `secrets` table and envelope

| Column | DDL type | v1 contract |
| --- | --- | --- |
| `id` | `INTEGER PRIMARY KEY` | Positive signed `i64` (`1..=i64::MAX`), allocated from the shared `maintenance_state` high-water mark, disjoint from `items.id` |
| `created_at` | `INTEGER NOT NULL` | Signed `i64` UTC Unix milliseconds; must match decrypted JSON `created_at` |
| `deleted_at` | `INTEGER NULL` | `NULL` when active; UTC Unix milliseconds when in Trash |
| `payload` | `BLOB NOT NULL` | `>= 41` bytes: `version (1) \|\| nonce (24) \|\| ciphertext (>= 0) \|\| tag (16)` |

Use `XChaCha20-Poly1305` (32-byte DEK, 24-byte `OsRng` nonce, 16-byte Poly1305 tag). Generate a fresh 24-byte nonce on **every** insert, edit, pin toggle, usage-count update, or restore re-encryption. Never persist a nonce counter.

| Byte offset | Length | Content |
| --- | ---: | --- |
| `0` | 1 | Envelope version byte (`0x01`); reject any other byte or empty blob before AEAD |
| `1..25` | 24 | Random `nonce` (`OsRng`) |
| `25..(len - 16)` | `>= 0` | Ciphertext of decrypted UTF-8 JSON object (no inner version prefix byte) |
| `(len - 16)..len` | 16 | Poly1305 authentication tag over ciphertext and payload AAD |

#### Payload AAD (v1)

```text
payload_aad = ascii("stash-secret-payload")
           || u8(payload_version)
           || i64_le(secrets.id)
```

Moving a blob to another `secrets.id` or reusing a `wrapped_key` blob fails Poly1305 verification before JSON parsing.

Synthetic fixture (`payload_version = 1`, `secrets.id = 42`, length `30` bytes):

```text
14 73 74 61 73 68 2d 73 65 63 72 65 74 2d 70 61
79 6c 6f 61 64 01 2a 00 00 00 00 00 00 00
```

Compact hex: `1473746173682d7365637265742d7061796c6f6164012a00000000000000`

#### Decryption sequence

1. Reject `payload.len() < 41`, `payload[0] != 0x01`, or `secrets.id <= 0` before calling the AEAD.
2. Verify the Poly1305 tag with `payload_aad` **before** parsing UTF-8 or JSON.
3. Validate UTF-8 (no BOM), reject duplicate JSON keys and unknown fields, and validate every field constraint below including `record.created_at == secrets.created_at`.
4. On any authentication or validation error, fail only the affected operation with a safe redacted error. Never emit partial plaintext and never overwrite the stored ciphertext.

### Decrypted UTF-8 JSON schema (v1)

Encode one UTF-8 JSON object with no BOM and no inner version prefix byte. Reject unknown fields and duplicate object keys. JSON integers must be exact integer tokens inside range (reject floats including `1.0`, strings, and booleans). Never include `frequency_score`.

| Field | Presence | JSON type and range | Validation / canonical rule |
| --- | --- | --- | --- |
| `name` | Required | `string` | Must satisfy `!name.trim().is_empty()` |
| `description` | Required | `string` | Absent description stored as `""` |
| `tags` | Required | `string[]` | May be `[]`. Each tag is trimmed (no leading/trailing whitespace), `1..=64` Unicode scalar values, internal spaces preserved. Preserve first-seen order. Reject duplicates under the versioned Rust tag normalization rule ([schema](schema.md#tags-normalization-display-and-privacy)). |
| `pinned` | Required | `bool` | `true` or `false` |
| `rows` | Required | `{ label, value }[]` | Length `>= 1`. Strict row object (reject unknown keys). `label`: required trimmed nonblank `string` (`label == label.trim() && !label.is_empty()`); duplicate labels allowed. `value`: required nonempty `string` (`!value.is_empty()`); preserve exact text verbatim including surrounding whitespace and newlines. Address rows by `0`-based array position (no `row_id` field). |
| `private_notes` | Optional | `string \| null` | Writers emit `null` when absent; readers treat omitted or `null` as `None`. Non-null must be nonempty (`!s.is_empty()`); writers treat whitespace-only input as `None` and emit `null`, preserving exact text on nonblank notes. |
| `search_private_notes` | Required | `bool` | Default `false`. Writers emit `false` when `private_notes` is `null`; search indexes nothing when `private_notes` is `None`. |
| `expires_at` | Optional | `i64 \| null` | Writers emit `null` when absent; readers treat omitted or `null` as `None`. Non-null is signed 64-bit UTC Unix ms. |
| `search_expiry` | Required | `bool` | Default `false`. Writers emit `false` when `expires_at` is `null`; search indexes nothing when `expires_at` is `None`. |
| `created_at` | Required | `i64` | Signed 64-bit UTC Unix ms. **Must equal `secrets.created_at`.** |
| `updated_at` | Required | `i64` | Signed 64-bit UTC Unix ms. **Must satisfy `updated_at >= created_at`.** |
| `usage_count` | Required | `i64` | `0..=i64::MAX` (matches SQLite signed `INTEGER` bounds in `items`) |
| `revision` | Required | `i64` | `1..=i64::MAX` (matches SQLite signed `INTEGER` bounds in `items`) |

Synthetic JSON fixture (`393` compact UTF-8 bytes without formatting whitespace; `434`-byte `payload` envelope):

```json
{
  "name": "Example API token",
  "description": "Synthetic fixture",
  "tags": ["Prod Keys", "infra"],
  "pinned": false,
  "rows": [
    { "label": "Token", "value": "example-token-value\n" },
    { "label": "Token", "value": "backup-token-value" }
  ],
  "private_notes": null,
  "search_private_notes": false,
  "expires_at": 1798761600000,
  "search_expiry": true,
  "created_at": 1767225600000,
  "updated_at": 1767225600000,
  "usage_count": 0,
  "revision": 1
}
```

### Storage allowlist and encrypted fields

Enforce the [storage boundary](../requirements/vault.md#storage-boundary). Every secret property outside the retention allowlist lives exclusively inside `secrets.payload`.

| Location | Fields | Constraint |
| --- | --- | --- |
| Plaintext `secrets` columns | `id`, `created_at`, `deleted_at`, `payload` | Table membership implies type `secret`. `deleted_at` enables locked retention cleanup and Trash indexing without decrypting. `secrets.updated_at`, `secrets.usage_count`, and `secrets.revision` must not exist as plaintext columns. |
| Encrypted inside `secrets.payload` | The 13 JSON fields above | Never store `frequency_score` anywhere in SQLite or JSON; compute dynamically in unlocked memory per [frequency ranking](../requirements/retrieval.md#frequency-ranking). |
| Unlocked memory only | `secret_meta`, secret-only tag names/counts, decrypted search tokens, merged `cached_order`, active secret draft, reveal timers | Never write secret tags, ranking metadata, search tokens, or excerpts into ordinary SQLite tables, `TEMP` tables, `item_fts`, `tags`, `item_tags`, `settings`, or disk-backed caches. |

### Ordered secret fields and private search

- Store `rows` as an ordered JSON array, never a map. Trim labels on save; preserve exact `value` text verbatim (including leading/trailing whitespace and newlines). Ignore a row only when both label and value are empty; reject any half-empty row and reject blank/whitespace-only names before sealing ([item validation](../requirements/items.md#stored-fields)).
- Use `0`-based positional array indices so reveal, copy, and row removal target the right row even with duplicate labels.
- Build private search tokens **only** in authorized unlocked memory using the same Rust tokenizer as ordinary search ([retrieval](retrieval.md#search)):
  - Always eligible while unlocked: `name`, `tags`, `description`, and row `label`s.
  - Conditionally eligible: `private_notes` only when `search_private_notes == true`; `expires_at` formatted as local `YYYY-MM-DD HH:mm` only when `search_expiry == true`.
  - **Never searchable:** secret `value`s. Never excerpt `private_notes` or secret values.
- Explicit `Expiry` filtering evaluates status (`Expired` includes the exact deadline, `Upcoming` is strictly future, `No expiry` is `None`) independently of `search_expiry`. Expiry is informational only: no deletion and no OS reminder.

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

| Event | Transition | Required side effect |
| --- | --- | --- |
| App launch / restart / restore reopen | Always `Locked` (if configured) or `Unconfigured` | Never persist an unlocked session across restarts or DB replacement. |
| App deactivation or minimize (minimize lock **off**) | Stays `Unlocked` | Conceal all revealed values immediately and cancel reveal timers even when default masking is off; require explicit Reveal or a fresh open on return ([reveal rules](../requirements/vault.md#reveal-and-copy)). |
| Manual lock, inactivity timeout, sleep (enabled), minimize (enabled) | `Unlocked` / `ChangePinInProgress` → `Locked` | Run the lock transition sequence below immediately. Use monotonic elapsed time; only deliberate app input extends inactivity (never rendering, background tasks, or timer ticks). Recheck on resume before displaying any sensitive view. |
| 60 s before inactivity lock | Stays `Unlocked` | Show one discreet inline warning beside editor status if the active secret draft is dirty (or immediately if edited inside the final 60 s). Do not steal focus. Never delay lock for confirmation. |
| Quit | Any → `Locked` → `Shutdown` | After draft resolution succeeds or is discarded, lock, zeroize sensitive memory, clear owned clipboard, finish/roll back writes, and close handles. |

### Lock transition sequence

1. **Issue a new generation on every unlock.** Scope the DEK, active secret draft, `secret_meta`, search/tag/detail results, Undo tokens, and in-flight sensitive tasks to a strictly monotonic `vault_session_id`. Reject any late KDF completion whose attempt token was cancelled or superseded.
2. **Serialize commit authorization with revocation.** Acquire the shared session-state gate inside the write transaction boundary (not merely on queue enqueue). If lock wins before authorization completes, roll back uncommitted work and zeroize temporary plaintext. If commit wins, keep the durable encrypted row and suppress any late sensitive UI response.
3. **Execute immediate lock revocation (outside the worker queue):**
   - Detach and mark `vault_session_id` revoked immediately so queued/running commands observe revocation without waiting behind DB work.
   - Cancel pending KDF, search, detail, Preview, tag-lookup, and Empty Trash confirmation work.
   - Discard the active secret draft (and any pending secret-draft decision) and revoke all visible and queued secret Undo actions.
   - Zeroize owned DEK, derived buffers, decrypted records, and `secret_meta`; invalidate merged `cached_order`.
   - Apply the [two-layer lock-time filter rules](../requirements/retrieval.md#stackable-filters) across in-memory view, saved workspace state, Back history, filter counts, and suggestions (secret-only tag redirect takes strict precedence over `Type = [Secrets]`, `Expiry`, and mixed `Type`).
   - Close secret details, remove the vault timer, and emit one discreet accessible toast following priority (`draft loss > reading/preview > secret search > "Vault locked."`, excluding quit, zero metadata leaked).
   - Clear only the owned clipboard generation (below). Reopening increments `vault_session_id` and never revives an old session, draft, Undo token, or pending callback.

### Race serialization matrix

| Concurrent race | Serialization point | Required outcome |
| --- | --- | --- |
| Late unlock finishes after cancel, close, lock, or quit | Unlock attempt token + state check before installing DEK | Reject completion, zeroize derived KEK and unwrapped DEK, remain `Locked`. |
| Secret save/edit vs. lock | Session gate checked at commit authorization inside write path | Lock first → rollback, draft discarded, no DB write. Commit first → durable row kept, suppress late UI confirmation/selection/cache update. |
| Counted copy usage update vs. content edit vs. lock | Serialize read-modify-encrypt against latest committed ciphertext inside worker | Merge latest live `usage_count` before re-sealing so edits never overwrite a newer count. If lock wins, rollback usage write without undoing the completed clipboard copy; report persistence failure safely. |
| Search, Preview fetch, or tag lookup vs. lock | Check `db_generation`, `view_request_generation`, and `vault_session_id` before publishing | Drop results—including empty results, counts, and suggestions—if revoked. |
| Lock followed immediately by unlock | Strictly monotonic `vault_session_id` (never a boolean flag) | Old callbacks, Undo tokens, drafts, and queued writes fail token comparison against the new session. |
| Lock during **Empty Trash** confirmation | Check `vault_session_id` in confirmation UI and inside delete transaction | Dismiss confirmation without deleting; require fresh unlock and new confirmation. |
| Lock during **Change PIN** | Shared session gate + atomic singleton row update | Roll back uncommitted rewrap; zeroize new PIN/KEK buffers; keep prior `vault` row. If rewrap already committed, keep new PIN and lock normally. |

## Clipboard and reveal boundary

- **Copy semantics.** Copy the complete secret value even while masked. Never automatically announce a secret value to assistive technology.
- **Ownership token.** Record `(copy_generation, comparison_digest_or_zeroized_copy)` in memory when Stash writes to the OS clipboard. Never persist copied values to disk or logs; wipe any in-memory comparison buffer on clear, lock, or quit.
- **Supersede rule.** Each copy increments `copy_generation` and replaces the previous clear timer, even when copying identical text. Timer A checks `current_generation == A` and no-ops if B superseded it.
- **Clear triggers.** Clear on timeout (`15`, `30` default, `60`, or `120` seconds per [Security preferences](../design/preferences.md#security)), vault lock, or shutdown—whichever occurs first.
- **External replacement.** Before clearing, read the current clipboard content and compare against the owned copy; if the user copied unrelated text externally, leave the clipboard untouched and drop ownership.
- **Reveal separation.** Temporary reveal (`10`, `15` default, or `30` seconds) affects only the opened field display; hiding a field cancels its timer. Application deactivation or minimization conceals all values immediately without waiting for the clipboard timer.
- **Failure handling.** If the OS clipboard is temporarily busy/unavailable on clear, retry briefly without unbounded looping and surface a safe non-leaking notice without logging clipboard contents.

## Deletion hygiene and residue evidence

See [evidence.md#vault-measurements](evidence.md#vault-measurements) for measured ordinary-canary residue counts and write overhead across variants.

- Keep `PRAGMA secure_delete=ON` enabled ([runtime](runtime.md#open-and-migrate)) as **best-effort defense** only—never claim forensic erasure.
- `secure_delete=ON` cannot erase historical bytes (ordinary plaintext or old secret ciphertext) in pre-checkpoint WAL frames, older backups or exports, APFS/NTFS/ext4/ZFS snapshots, SSD wear leveling/TRIM internals, OS swap/pagefile, hibernation images, crash/core dumps, or allocator/UI string copies outside Rust `Zeroizing` ownership.
- **Redacted diagnostics.** Errors, logs, traces, and copied technical details must omit bound SQL parameters, decrypted payloads, PINs, KEKs, DEKs, clipboard values, private paths, and query text. Emit only structured error codes and counts; implement redacted `Debug` on decrypted secret types.

## Verify

Run [security acceptance](../requirements/acceptance/security.md) on disposable databases with unique synthetic markers in every secret field (`name`, `description`, `tags`, `rows.label`, `rows.value`, `private_notes`, `expires_at`):

1. Assert wrap AAD and payload AAD encoders match the exact synthetic hex fixtures byte-for-byte, and verify the synthetic JSON fixture round-trips with `434`-byte envelope length (`41 + 393`).
2. Exercise deferred PIN setup (cancel from clean and dirty Note drafts, leading zeros, mismatch, Reveal toggle), unlock cooldown, and Change PIN (wrong current PIN, cancel, forced write failure, successful rewrap preserving items and rejecting old PIN).
3. Feed malformed `vault` rows (`singleton != 1`, unknown `envelope_version`, wrong `kdf_alg`/`wrap_alg`, `salt` length `!= 16`, `wrapped_key` length `!= 72`, `kdf_memory_kib` outside `8192..=262144`, `kdf_iterations` outside `1..=16`, `kdf_lanes` outside `1..=8`) to unlock and backup restore; assert rejection **before** Argon2id allocation.
4. Verify tampered ciphertext, `payload.len() < 41`, `payload[0] != 0x01`, swapped `secrets.payload` between two IDs, reused `wrapped_key` blob, unknown/duplicate JSON keys, invalid integer types, duplicate normalized tags, invalid row/empty-value inputs, and mismatched `created_at` fail without partial plaintext or overwriting stored ciphertext.
5. Verify repeated labels, leading/trailing whitespace and newlines in `value`, `0`-based positional row addressing, all four `(search_private_notes, search_expiry)` flag combinations, zero matches for secret values, and absence of `frequency_score`, `updated_at`, `usage_count`, and `revision` plaintext columns on `secrets`.
6. Exercise every row in the race serialization matrix: late unlock after cancel/lock, both secret commit/lock orders, usage copy interleaved with edit and lock, delayed search/Preview/tag lookup across lock, lock followed by immediate unlock, lock during Empty Trash confirmation, and lock during Change PIN. Confirm ordinary reads stay unaffected.
7. Test clipboard copy A → copy B (distinct and identical text), external replacement, timeout, lock, and quit. Confirm only the active owned generation clears.
8. Search DB, WAL, temp files, snapshots, ordinary exports, logs, traces, and error outputs for all plaintext markers; confirm zero hits while documenting the OS/snapshot/crash-dump limits above.
