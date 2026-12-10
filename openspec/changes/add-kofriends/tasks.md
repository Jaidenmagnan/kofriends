# Tasks

## 1. Service and deployment

- [x] 1.1 Add the Supabase migration for profiles, enrollment, friendships, sharing preferences, and current status. Document deployment and verify that the migration succeeds locally and on the development project.
- [x] 1.2 Use Supabase Auth for email/password sign-in and device-scoped sign-out. Implement initial enrollment with a single-use code and authenticated username edits. Test invalid credentials, expired and reused enrollment codes, two sessions for one account, and revocation of one session.
- [x] 1.3 Implement friend invitations, removal, and the authorized feed. Test pending, accepted, removed, and unrelated accounts, and verify a rename preserves the friend entry and exposes no email.
- [x] 1.4 Implement conditional writes and privacy updates. Test private-by-default behavior, metadata withdrawal, account pause, concurrent stale writes, and absence of history.

## 2. KOReader plugin

- [x] 2.1 Add the Friends menu with enrollment, sign-in, sign-out, username editing, friend management, and feed refresh. Verify accepted-friend title and percentage rendering and bounded failure behavior in the emulator.
- [x] 2.2 Read KOReader document progress and wire publishing, per-book controls, and account-wide pause. Verify private titles and progress are absent from requests and reconnect applies pending privacy before any new publication.
- [x] 2.3 Document plugin installation, signing into multiple devices, and offline privacy behavior. Verify the instructions against the packaged plugin and the deployment guide.

## 3. Device integration

- [ ] 3.1 Install on a Kindle and a Kobo, sign into the same account on both, and use a second account to verify one friend entry after a rename, alternating progress, privacy withdrawal, and reconnect.
- [x] 3.2 Simulate service outage and quota errors and verify local reading continues and the Friends menu reports temporary unavailability.
