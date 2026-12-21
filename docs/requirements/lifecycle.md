# Data lifecycle

[Requirements](../REQUIREMENTS.md) · [Trash controls](../design/workspace.md#trash) · [Preferences](../design/preferences.md)

## Retention and restoration

Move an item to Trash immediately unless confirmation is enabled. Record `deleted_at` in UTC. Exclude the item from ordinary browsing and search. Offer Undo for five seconds after success. Undo follows the restore rules.

The deadline is `deleted_at + 30 × 24 hours`. Check it before displaying results on startup, on resume, periodically while running and again before restore. Remove expired records and search entries without unlocking the vault. If the app was closed at the deadline, purge on next start. Never permit late restoration. If cleanup fails, exclude expired items and report the failure.

Restore the original ID, type, contents, metadata, pin, creation and update times, usage information, expiry and search flags. Clear deletion state and rebuild eligible search entries. Restoration adds no use or edit bonus. Stay in Trash and confirm success. A subsequent deletion starts a new period.

Always confirm early permanent deletion. Empty Trash applies to the entire bin regardless of visible filters. Require an unlocked configured vault before counting or deleting hidden items. If no vault exists, no unlock is necessary. Show the total affected count in the confirmation. Recheck authorization before committing. Cancellation changes nothing.

## Reminders

Use native desktop notifications on each platform. Consolidate approaching Trash deadlines into at most one reminder per day. Respect operating system preferences. Check on launch or during normal execution according to [Notifications](../design/preferences.md#notifications). No process remains running to deliver reminders.

Keep system notifications generic. For example, “Items in Trash will be permanently deleted soon.” Never include titles, values or information that reveals locked secrets. Exclude locked secrets from notification calculations. Open Trash on activation and recheck access. Secret expiry itself generates no notification.

## Backup and portability

- Provide one-click local backup. Capture a consistent SQLite snapshot including committed WAL changes. Preserve encrypted vault payloads and required key material in protected form. Never rely on copying only the live main database file.
- Run optional scheduled backups while the app is running. Rotate only successful automatic snapshots under the configured retention policy. Preserve manual backups. Report failure without removing the last usable snapshot.
- Before restore, explain that the snapshot replaces current data and may bring back deleted items. Resolve unsaved work, validate the snapshot and confirm replacement. Preserve the current database if replacement fails. Restart if needed. Start locked and apply overdue Trash cleanup before showing restored results.
- Permanent deletion affects the active database. Older independent backups retain their contents. Explain the risks of user-managed synchronization of the live database in Help.
- Export one selected note or snippet, or all eligible notes and snippets, as JSON or Markdown. Import Stash JSON. Validate input before writing and report invalid data without exposing content.
- Export secrets as a password- or key-protected encrypted bundle by default. Plaintext export requires explicit selection, a warning and fresh master-password authentication. Keep it separate from ordinary export.

## Startup and shutdown

Restore valid window geometry and the configured startup view. Start with a fresh query and filters. On first launch, show the empty Home experience. Resolve unsaved drafts before closing the final window. Stay or a failed save keeps recoverable work open.

On confirmed quit, lock the vault, clear sensitive memory and owned clipboard data, finish or roll back transactions, release resources and terminate. On an unrecoverable failure, attempt the same cleanup where possible. Use the [failure message](../design/preferences.md#failure-recovery) to state what completed and what the user can do. Never claim a failed write succeeded.
