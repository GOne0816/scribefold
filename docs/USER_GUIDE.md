# Scribefold user guide

## Install and start

1. Download the [signed Android APK](https://github.com/GOne0816/scribefold/releases/download/v1.0.43/scribefold-1.0.43-android.apk). Android 7.0 (API 24) is the minimum. This release was verified on a Samsung Galaxy S23 FE.
2. Open the downloaded APK. Android may ask you to allow installation from the browser or file manager you used.
3. Choose **Start on this device** to use the local library or **Continue with Google** for sync.

For an in-place update, open the new APK over the existing Scribefold installation. Android checks that the signing identity matches. Back up unsynced notes before changing devices or signing identities.

## Notes and journaling

- Tap **New note** to start writing. Scribefold autosaves. To date an untitled note, open the editor’s **Note options → Use today as title**. Add a label if you want to group journal entries.
- The editor pill groups **Block**, **Format**, and **More**. Block types include headings, lists, checklists, quotes, code, tables, images, and structured blocks.
- Use search and label filters in the library. Tap the book icon at the right of search to reach **Templates**, **Manage labels**, **Archive**, **Locked**, and **Trash**. Within a note, open **Find in note** or **Version history** from the editor menu.
- Tap a Details or Login card’s title to expand it, then tap a displayed value to copy it. Tap a Calculation result to copy that result.
- Set **Trash retention** to 7, 14, 30, or 90 days in Settings. Trashed notes show their remaining time.
- The settings sheet has **Account**, **Preferences**, and **More** tabs. Search for a setting to jump to it. Under Appearance you can choose Light, Dark, System, the accent, or AMOLED black. A note's color controls its editor accent.

## Sync and backup

Sign in with the same Google account on each device and check for **Synced** in the app before moving devices. Your offline edits are saved locally and queued for sync. The **Account** tab shows status and retry controls when a transfer fails. When both devices edit the same note, the newest full-note version wins.

Use the share button for an individual note or find **Export all notes as Markdown** in Settings for an ordinary-note backup. Bulk export includes archived notes and excludes protected content and Trash. Keep exported files private when they contain personal information.

## Note lock and recovery

Choose **Lock & encrypt** in the editor menu. Follow the master PIN setup, then enable strong fingerprint authentication on a supported Android device if desired. When the Android fingerprint prompt appears, **Use PIN** opens the Scribefold master PIN entry.

Google account verification protects recovery and can ask you to reselect the linked account. To recover a synced locked note on another phone, use the same account and set up the device's master PIN. Recovery requires the synced note and recovery data. A local-only or unsynced note does not have a cloud backup. Keep the original app and its storage available until the new device can open the notes you need.

Recovery keys for recoverable notes are stored under the account in Firestore. Treat authorized Firebase project administrators as trusted. Only show a locked note's title on a card when you are comfortable sharing that title on your screen.
