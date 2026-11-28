# Compact login blocks

## Use the fields

1. Open a note, tap the pill's **+**, then the key icon (**Login details**). Swipe the type row if needed. No field labels need to be typed.
2. Fill **Platform / site**, **Email / username / ID**, and **Password**. The platform is free-form: Gmail, Instagram, Facebook, Spotify, Discord, Steam, GitHub, or any custom name.
3. The keyboard's Next moves between fields. Done, the chevron, or the pill's Finish editing collapses the entry. Each change autosaves.
4. A saved entry takes one compact row: platform, account, two small copy icons and an expand chevron. The person icon copies only the ID; the key icon copies only the password. Passwords are hidden by default; expand and use the eye to reveal/hide.
5. Add another entry through **+ → Login details**. A filled entry stays intact. An empty active block can be reused. Copying preserves password spaces and punctuation, and shows feedback inside its icon for two seconds.

## Expand/collapse motion — 1.0.45

Login cards now share the Details card’s top-aligned 180 ms ease-out height animation. Opening/closing clips at native text size, without scaling or fading glyphs. The wrapper stays mounted while typing and moving between fields; password masking resets on collapse. Reduced motion skips the animation, and Find uses final geometry for accurate match reveal. No setup or new permission is needed.

## Find an account without scrolling

With two or more login blocks, **Find login** appears in the note's top bar. Search by platform, email, username or ID, then copy directly from the filtered result. Search does not inspect passwords. The home search also finds platform/account metadata. Entries in the search sheet and version preview are read-only, with copy/reveal available.

## Existing notes

To convert an existing Callout containing just labelled `Email:` / `Mail:` / `Username:` and `Password:` fields, focus it and choose **+ → Login details**. An optional `Platform:` / `Site:` label is recognized. Values transfer without retyping; Undo returns the original block. If additional prose or ambiguous fields exist, a new empty login block is inserted and the existing block stays intact.

Existing Callouts keep their original content and now use small copy icons instead of large buttons. Ordinary prose is never rewritten automatically.

## Storage and compatibility

Login fields travel with the note in local storage, the offline outbox, Google sync and version history. Even a password-only block counts as content for empty-note cleanup. Hold a reading entry for 0.65 seconds to reorder or drag to the delete pill; the main pill's movement tools and Undo also work.

Home previews and text sharing include platform/account metadata, without login passwords. Explicit Markdown export includes all three fields. Password masking is a display feature. In 1.0.28+, use the optional **… → Lock & encrypt** on the containing note to protect its content, retained history and images with that note’s own password. See [per-note encryption](LOCK_AND_ENCRYPTION.md). Ordinary unlocked notes retain the existing storage and owner-only Firestore access. Android explicit credential copies use the existing sensitive clipboard marker.

Install the current APK as an **Update**, keeping the existing installation. Other devices reading these new blocks should also use version 1.0.16 or later. The current build continues reading older notes and history. No new Firebase setup, permissions, dependencies, CLI login, rules publication or code edits are required for this configured workspace.
