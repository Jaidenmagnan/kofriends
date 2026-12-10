# Design

## Context

The workspace has OpenSpec configuration and starts with no application code. KOReader's bundled progress-sync plugin is a reference for its menu registration, document progress, and networking integration. [KOReader progress-sync plugin](https://github.com/koreader/koreader/tree/master/plugins/kosync.koplugin)

## Goals / Non-Goals

- Keep one current status per account and support intermittent e-reader Wi-Fi.
- Keep the first release focused on invited friends, current status, and privacy controls. Reading history, public profiles, and chat are outside its scope.

## Decisions

### Backend and hosting

Use Supabase Free for managed email/password authentication and Postgres on the supplied project. The KOReader plugin uses the publishable key and its device session over HTTPS. Authenticated Postgres functions enforce access and privacy rules against tables in a private schema. Refresh the feed on demand and limit background progress writes. Supabase Free can pause inactive projects after one week. [Supabase pricing](https://supabase.com/pricing)

### Accounts and friends

Readers enter email and password on each device. If Supabase rejects the credentials as invalid, the plugin attempts self-service signup. Supabase prevents duplicate accounts for an existing email and manages password hashing, authentication rate limits, and refresh tokens. On the first authenticated profile request, Postgres creates a profile with the default username Reader. The plugin stores device session tokens locally and uses local-scope sign-out. Password recovery is deferred. Immediate access after signup uses the Supabase Email provider with Confirm Email disabled.

Key friendships, settings, and reading status to a stable account ID. The username is editable and can be shared by multiple accounts. A separate single-use friendship code identifies the inviter. Each feed read checks current friendships and resolves the current username. Email stays in Supabase Auth.

### Status and privacy

Store account-wide pause, explicit per-book sharing preferences, and one current status per account. Match identical file copies across devices using an account-keyed fingerprint derived locally from the file contents. Keep raw hashes, filenames, local paths, and private book metadata on-device. A different edition or changed file requires its own explicit sharing decision.

Check the current sharing preference before transmitting a title or progress. Use server-issued revisions to conditionally accept status writes and atomically invalidate in-flight updates when privacy changes. A stale device must discard conflicting updates and re-read permissions before publishing fresh activity. Selecting a private book clears the account's visible status without sending the book's metadata. Disabling sharing clears the visible status, and resuming waits for a fresh eligible reading event. Do not replay queued reading snapshots on reconnect. Retry pending privacy changes before any publication from that device.

### Risks / Trade-offs

- Offline privacy changes take local effect immediately. Other devices and friends see the server change after it is confirmed. Show pending state clearly and avoid persistent friend-feed caching.
- A previously seen title can remain known to a friend. After a confirmed privacy change, refreshed feeds omit the withdrawn status.
- Device networking varies. Verify actual Kindle and Kobo behavior, including Wi-Fi reconnect and HTTPS certificate validation, before release.

## Migration Plan

Apply the Supabase migration and verify it with rollback-only test fixtures before distributing the plugin. If the deployment must be rolled back, disable status writes first and preserve the ability to withdraw a shared status until the service is restored.
