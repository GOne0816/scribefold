# Swipe alignment, editor settings and colors — 1.0.21

For the subsequent checkbox spacing and block styling refinements, see [1.0.22 writing rhythm](WRITING_RHYTHM.md). Gesture and settings behavior below remains available.

## Hold and move

Hold a reading block for about **650 ms**. Move **left to Copy**, **right to Delete**, or vertically to reorder. A single tap enters editing, where long presses retain native text selection. Finish editing before using the block gesture.

The initial intentional movement locks the direction for the entire gesture. Horizontal movement never reaches Flutter's reorder engine, so moving the finger up/down during a swipe does not move the held row, open gaps between neighbouring blocks or scroll the page. A vertical reorder cannot turn into Copy/Delete by drifting sideways. Release and hold again to choose another action.

At **72 logical pixels**, the swipe arms and gives a haptic cue. The action icon and label sit centered in the space actually revealed behind the row. Short reveals show only the icon; Copy/Delete text appears when it fits, including at enlarged text sizes. Foreground travel is capped at 112 px. Returning toward the starting point or cancelling does not act.

Copy preserves the complete typed subtree; open another note and use **Copy and paste → Paste block** in the pill. The account-scoped private clipboard clears on account change/app close. Delete includes children and supports Undo. Existing Move up/down pill actions remain available.

## Larger circular checkboxes

At the normal 16 px editor font, circles are **22 px**, up from 16 px. They scale with text and retain a normal word-space before the label. Rows still use text-line height without automatic top/bottom padding, margin or gaps. Editor, history and cards share the geometry, including nested continuation alignment. Deliberate block spacing remains unchanged.

## Optional Quote and Callout copy icons

Open the home **Settings gear → Editor**. Use **Quote copy button** and **Callout copy button** independently. Both start enabled. Preferences apply immediately and persist on this device across app restarts, including history previews. Code's copy button remains available. Hiding an icon does not alter note text, history or typed-block copying; these display preferences are not synced to other devices.

## Nine accents

Select a home card, open **Accent color**, then scroll the same pill's swatch rail. Violet, Cyan, Pink, Amber and Blue are joined by **Mint, Peach, Coral and Slate**. Notes retain their chosen color in local JSON, Google sync and history; themes resolve the associated text/background contrast.

The Firestore color allowlist was updated through Firebase Console for `YOUR_FIREBASE_PROJECT_ID`. Existing owner-only access and all other validation rules remain unchanged. [Publication proof](setup-proof/palette-rules-1.0.21.png). No user setup, CLI access or code edits are needed.

## Install and verify on the phone

1. Open [Nexa Notes 1.0.21](../releases/Nexa-Notes-1.0.21-Android.apk) on an arm64 Android 7.0+ phone.
2. Choose **Update** over the existing installation; keep the installed app so local notes remain.
3. Hold and swipe left/right, then move vertically before releasing: only the initially chosen action should respond. Check a separate vertical reorder, checkboxes and both Editor switches with your usual keyboard.
4. Choose a new accent and wait for **Synced** before checking it on another device signed into the same account.

Automated tests and widget renders cover these changes. No physical Android device was connected during this pass, so actual phone gesture feel and live cross-device sync remain to be checked after updating.

## Reviewed renders

[Copy lane](visual-qa/1.0.21-swipe-slot-copy.png) · [Delete lane](visual-qa/1.0.21-swipe-slot-delete.png) · [Dark tasks](visual-qa/1.0.21-editor-actions-dark.png) · [Light tasks](visual-qa/1.0.21-editor-actions-light.png) · [Dark settings](visual-qa/1.0.21-settings-dark.png) · [Light settings](visual-qa/1.0.21-settings-light.png) · [Copy icons hidden](visual-qa/1.0.21-copy-buttons-off.png).
