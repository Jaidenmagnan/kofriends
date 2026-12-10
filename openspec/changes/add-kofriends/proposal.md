# Proposal

## Why

Friends need a lightweight way to see what each other is reading from inside KOReader. A reader who switches between Kindle and Kobo should appear as one friend and control what both devices share.

## What Changes

- Add a **Friends** menu to the Lua plugin `kofriends.koplugin` on Kindle and Kobo.
- Let users add friends through mutual invitations and see each friend's current shared title and percentage.
- Let users sign into one account on Kindle and Kobo with email and password and change the username friends see.
- Provide private-by-default books and an account-wide pause.
- Provide a deployment that fits within a hosted free tier for a small group.

## Capabilities

### New Capabilities

- `friends-reading-status` covers friend connections, shared reading status, multi-device accounts, and privacy.

### Modified Capabilities

## Impact

Adds a KOReader plugin, and a hosted Supabase project for Auth and Postgres. Scope is limited to social status. Ebook transfer, reading-position synchronization, and forgotten-password recovery are outside the first release.
