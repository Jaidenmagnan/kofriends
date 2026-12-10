# kofriends

A KOReader plugin for sharing your current book and reading percentage with accepted friends. Sign into the same account on Kindle, Kobo, and the KOReader desktop emulator.

## Install

Copy the whole `kofriends.koplugin` folder into KOReader's `plugins` folder and restart KOReader. For a Linux AppImage installation, the user plugin directory is typically `~/.config/koreader/plugins/`. The plugin uses this project's hosted Supabase URL and publishable key.

Open KOReader's top **Tools** menu and choose **Friends**. Signed-in readers go straight to the list. Use the gear icon to open **Friends settings**.

## Prepare test accounts

The project owner provisions accounts. In your dedicated Supabase test project:

1. In **Authentication → Sign In / Providers**, turn off **Allow new users to sign up**. Keep the Email provider enabled.
2. In **Authentication → Users**, use **Add user → Create new user** to create two email/password users. Enable **Auto Confirm User** for these test accounts.
3. Run the following in the **SQL Editor** to generate two one-time enrollment codes. Each code expires after 24 hours. Share each code privately with its intended recipient.

   ```sql
   insert into kofriends.enrollment (code)
   values (gen_random_uuid()), (gen_random_uuid())
   returning code;
   ```

4. Sign in on two separate emulator profiles with the two test users. On each account's first sign-in, enter a username and its enrollment code. Reopen **Friends** to retry enrollment if you dismiss the form. The same account uses the same email and password on other devices and only enrolls once.

On Linux, launch separate desktop profiles by setting a different `XDG_CONFIG_HOME` for each KOReader AppImage process. For example, use `XDG_CONFIG_HOME="$PWD/emulator-a" ./koreader.AppImage` and repeat with `emulator-b`. Each profile loads plugins from its own `koreader/plugins` directory under that config path.

## Try the Friends flow

1. In **Friends settings** on account A, choose **Create friend invitation**. In **Friends settings** on account B, choose **Accept friend invitation** and enter the code.
2. Open a book as account A and select **Friends settings → Share this book**. Open **Friends** on account B, or select **Refresh friends** in its settings if the list is already open. It should show A's username, book title, and percentage.
3. Rename account A and refresh B. The same friend entry should show the new name.
4. Make the book private or pause all sharing on A. Refresh B and look for **No shared status**. If A was offline, the plugin displays a pending message and applies the privacy change when it reconnects.
5. Sign into account A from another device or emulator profile. The same friend entry should reflect progress from either reader. Use identical copies of the book to test shared per-book settings.

## Deploy the database to another Supabase project

Enable the Data API for `public`, apply [the migration](supabase/migrations/20261210000000_kofriends.sql) as the database owner, and set the URL and publishable key in `kofriends.koplugin/kofriends_api.lua`. Keep database credentials and secret API keys server-side. The database functions are exposed to authenticated users and the tables live in a private schema.

Run [the database checks](supabase/tests/reading_status.sql) as the database owner after migrating. The test fixtures are rolled back.
