# Friends Reading Status

## Purpose

Lets KOReader users share their current book and reading progress with accepted friends while controlling visibility across their devices.

## ADDED Requirements

### Requirement: Friends menu and access
The plugin SHALL provide a Friends menu in KOReader on supported Kindle and Kobo devices. Friends SHALL be able to connect by invitation and acceptance. Only currently connected friends SHALL receive an account's shared reading status.

#### Scenario: View a friend who is sharing
- **WHEN** a reader opens or refreshes Friends and an accepted friend has a shared status
- **THEN** the menu shows the signed-in reader first, followed by friends with their usernames, shared titles, reading percentages from 0 to 100, and cover thumbnails when available

#### Scenario: Connection is pending or removed
- **WHEN** a reader refreshes Friends after an invitation is sent but before it is accepted, or after either party removes the friendship
- **THEN** the other account's reading status is absent

### Requirement: One account across devices
A reader SHALL be able to create an account from Friends by entering a new email and password, then sign in on Kindle and Kobo with those credentials. Eligible updates from either device SHALL update one shared status under the same friend entry.

#### Scenario: Open Friends with a new account
- **WHEN** a reader enters a new email and valid password on a deployment with email confirmation disabled
- **THEN** the account is created and Friends opens with the default username Reader

#### Scenario: Switch e-readers
- **WHEN** a reader signs into a second device with the same credentials and reports fresh eligible progress from it
- **THEN** friends see one entry with the latest accepted status

### Requirement: Editable username
A signed-in reader SHALL be able to change the username shown to friends. Usernames MAY be shared by multiple accounts. Email addresses SHALL be kept out of friend invitations and feeds.

#### Scenario: Rename a profile
- **WHEN** a reader changes their username and an accepted friend refreshes the Friends menu
- **THEN** the existing friend entry shows the new username with the same friendship and reading status
- **AND** the reader can still sign in with their existing email and password

#### Scenario: Sign out on one device
- **WHEN** a reader signs out on their Kindle
- **THEN** the Kindle session ends and their signed-in Kobo session remains usable

### Requirement: Per-book privacy and account-wide pause
Sharing SHALL require explicit permission for each book. Readers SHALL be able to make a book private and pause all sharing for their account. Private book titles, progress, and covers SHALL stay on-device. Friends SHALL see the same absence of status for private activity and for an account with no shared status.

#### Scenario: Open a private book
- **WHEN** a connected reader opens a book without sharing permission
- **THEN** the plugin clears the previous shared status without transmitting the private book's title or progress

#### Scenario: Withdraw sharing across devices
- **WHEN** the service confirms that the currently shared book was made private or the account paused sharing
- **THEN** refreshed feeds omit the previous status and a stale write from another device cannot restore it
- **AND** a confirmed per-book setting applies to identical copies on linked devices

#### Scenario: Restore sharing
- **WHEN** a reader resumes sharing or explicitly shares a previously private book
- **THEN** only a fresh eligible reading event can publish status

#### Scenario: Change privacy offline
- **WHEN** a reader makes a book private or pauses sharing without a network connection
- **THEN** the plugin suppresses local publication, shows the change as pending, and synchronizes the privacy change before publishing again from that device

### Requirement: Service interruptions
KOReader SHALL remain usable for reading when the Friends service is offline or at its free-tier quota.

#### Scenario: Refresh fails
- **WHEN** the plugin cannot refresh the Friends list
- **THEN** it reports that the feed is unavailable and reading remains usable
