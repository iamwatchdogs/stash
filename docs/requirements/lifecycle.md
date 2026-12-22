# Data lifecycle

[Requirements](../REQUIREMENTS.md) · [Trash controls](../design/workspace.md#trash) · [Preferences](../design/preferences.md)

## Retention and restoration

Move an item to Trash immediately unless confirmation is enabled. Record `deleted_at` in UTC. Exclude the item from ordinary browsing and search. Offer a [five-second Undo](../design/preferences.md#feedback) after success. Bind it to the item ID and deletion event. Both Undo and Restore require a current, unexpired deletion and authorization. Ignore a stale action after another restore, purge or later deletion.

The deadline is `deleted_at + 30 × 24 hours`. Check it before displaying results on startup, on resume, periodically while running and again before restore. Remove expired records and search entries without unlocking the vault. If the app was closed at the deadline, purge on next start. Never permit late restoration. If cleanup fails, exclude expired items and report the failure.

Restore the original ID, type, contents, metadata, pin, creation and update times, usage information, expiry and search flags. Clear deletion state and rebuild eligible search entries. Restoration adds no use or edit bonus. For **Restore** from Trash, stay in Trash and confirm success. For **Undo**, stay on the originating Home or Search grid. If deletion closed Preview, restore its selection and detail in the originating workspace when the item still qualifies. Preserve query, filters, order and scroll anchor. If the user already navigated elsewhere, refresh the data without redirecting them. A subsequent deletion starts a new period.

On vault lock, revoke visible and queued secret Undo actions immediately. Remove sensitive context. Unlock never resumes Undo. Restore through Trash before the deadline.

### Permanent deletion

Always confirm early permanent deletion. For **Empty Trash** follow this sequence.

1. If a configured vault is locked, block the operation regardless of contents. Never query or display hidden counts. Use the same disabled action and adjacent Unlock affordance even for an apparently empty bin. Never offer a visible-only purge. Proceed only after successful authentication. Skip authentication if no vault exists.
2. Count the entire eligible bin. If empty, show the empty state. Otherwise show the total and state that permanent deletion includes items hidden by search and filters. Require explicit confirmation.
3. Recheck authorization and the affected set before committing. Invalidate the dialog on lock. Require fresh confirmation if the set changes. Cancellation deletes nothing. Scheduled retention cleanup remains independent.

## Reminders

Use native desktop notifications on each platform. Consolidate approaching Trash deadlines into at most one reminder per day. Respect operating system preferences. Check on launch or during normal execution according to [Notifications](../design/preferences.md#notifications). No process remains running to deliver reminders.

- **Launch** checks once after startup cleanup and the first usable window.
- **While running** checks at that same point, after resume and at the next threshold crossing or local midnight. Coalesce simultaneous checks. Recheck deadlines and access before delivery.
- Persist the last successful OS submission date across restarts. Suppress further submissions that local calendar day across modes. Skip expired records and include remaining lifetimes up to the chosen threshold. Permission denial never blocks cleanup.

Keep system notifications generic. For example, “Items in Trash will be permanently deleted soon.” Never include titles, values or information that reveals locked secrets. Exclude locked secrets from notification calculations. Open Trash on activation and recheck access. Secret expiry itself generates no notification.

## Backup and portability

- Provide one-click local backup. Capture a consistent SQLite snapshot including committed WAL changes. Preserve encrypted vault payloads and required key material in protected form. Never rely on copying only the live main database file.
- Run optional scheduled backups while the app is running. Rotate only successful automatic snapshots under the configured retention policy. Preserve manual backups. Report failure without removing the last usable snapshot.
- The restore confirmation must say “This backup replaces current data. Previously deleted items can return. Items already past their Trash deadline will be removed immediately.” Resolve unsaved work, validate the snapshot and confirm replacement. Preserve the current database if replacement fails. After replacement invalidate pending requests, Undo actions, cached views and Back history from the previous database. Clear owned sensitive clipboard data. Restart if needed. Start locked and apply overdue Trash cleanup before showing restored results.
- Permanent deletion affects the active database. Older independent backups retain their contents. Explain the risks of user-managed synchronization of the live database in Help.
- Export one selected note or snippet, or all eligible notes and snippets, as JSON or Markdown. Import Stash JSON. Validate input before writing and report invalid data without exposing content.
- Export secrets as a password- or key-protected encrypted bundle by default. Plaintext export requires explicit selection, a warning and fresh master-password authentication. Keep it separate from ordinary export.

## Startup and shutdown

Restore valid window geometry and the configured startup view. Start with a fresh query and filters. On first launch, show the empty Home experience. Use [draft resolution](items.md#leaving-or-continuing-a-session) before closing the final window. Stay or a failed save keeps recoverable work open.

On confirmed quit, lock the vault, clear sensitive memory and owned clipboard data, finish or roll back transactions, release resources and terminate. On an unrecoverable failure, attempt the same cleanup where possible. Use the [failure message](../design/preferences.md#failure-recovery) to state what completed and what the user can do. Never claim a failed write succeeded.
