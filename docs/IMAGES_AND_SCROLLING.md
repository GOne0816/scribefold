# Images and lighter scrolling — Android 1.0.26

This page records the original 1.0.26 image/scrolling update. The current 1.0.27 APK adds an [image viewer](IMAGE_VIEWER.md) and replaces the separate text-below-image row with the existing **+ → Text** command. Use the current APK linked in the main README.

Home scrolling now uses a lazy bento sliver: cards are mounted near the viewport instead of building the whole collection. Variable-height and wide tiles, pinned sections, filters, selection, note colors and the existing 48 px card fade remain. Measurements are cached and replaced when note content, available width or text scale changes.

Note opening/closing retains the rounded Hero animation and soft fade. Its flight paints a small read-only text preview rather than live rich-text editors or decoded photos. The home grid waits until the reverse flight finishes before reordering updated notes. The editor creates rich-text controllers as blocks come into view instead of constructing every document on entry. Android reduced-motion support remains.

## Add a photo

1. Open a note, then tap the pill's **+ → Image** icon. Android's image document picker opens; select one image. No broad gallery permission is requested.
2. The image fills the document width with its natural aspect ratio and 12 px rounded corners. The small image icon replaces it; the return arrow below adds a text paragraph.
3. Hold the image to reorder it, or use the existing left Copy / right Delete gestures. Block actions → Copy and Paste block work between notes, including photo metadata and cached image data. Undo/Redo retain the image.
4. On Home, a compact thumbnail appears in the card. History previews also show images. A loading/error placeholder retains the image's dimensions, and Retry can reload it online.

Selected images become private app-managed JPEG copies, with the long edge at most 1920 px and each file at most 600 KiB. Rotation is corrected; transparent images are composed over white. Optimization runs on a native background worker, and the source photo remains unchanged. Animated formats are imported as a still image when Android can decode them. This version supports image selection, not taking photos, cropping, captions or full-screen zoom.

## Offline, backup and export

A local-only note keeps its photos in the private guest workspace. Signing in copies that workspace's photo files before migrating notes. Account caches stay separate. Already-downloaded images work offline; a restored phone needs a connection to download each photo the first time it is displayed.

Google sync stores optimized bytes in immutable, owner-only Firestore documents under `users/{uid}/notes/{noteId}/images/{sha256}`. Note/history JSON contains only compact references and dimensions. Batches of up to six images finish before the corresponding note/history reference is published; interrupted uploads retry. A missing or damaged photo keeps the draft pending and reports a sync error instead of claiming it synced. The existing whole-note last-write-wins policy still applies.

A photo removed from a block stays available to earlier retained versions. Permanent note purge queues attachment and version cleanup with durable retries. Local cached photo files are retained by this version; this is not secure erasure of local cache bytes.

Settings → **Export all notes as Markdown** exports a `.md` file for text-only collections. If there are photos, it shares a `.zip` containing `Nexa-Notes.md` plus `images/*.jpg`, so relative Markdown image links remain portable. The ordinary Share note action remains text-only. As before, explicit exports include Login details values, so choose the share destination deliberately.

## Install and manual steps

For the configured `YOUR_FIREBASE_PROJECT_ID` project, **no additional Firebase or code setup remains**. The tested owner-only image rules were published through the Firebase Console with your approval on 8 November 2026. Existing note/history validation remains in place. [Published revision](setup-proof/image-rules-published.png).

1. Install **Nexa-Notes-1.0.26-Android.apk** as **Update**, without uninstalling.
2. Update other devices before opening/editing notes containing images; older app builds do not understand the new block kind.
3. For backup, sign in with the same Google account and wait for **Synced** before uninstalling or clearing app data. Local-only content cannot be restored after uninstall.
4. Add a photo, switch offline, reopen it, and check the opening/scrolling feel on your phone. To verify recovery, open the note on another updated device using the same account while online.

No Firebase CLI access, Storage bucket, billing upgrade, dependency upgrade or new Android permission was needed. For a different Firebase project, complete [Firebase setup](FIREBASE_SETUP.md) and publish this repository's tested `firebase/firestore.rules` to that project's database before using photo sync.

## Verification and limits

The final release record is in [VALIDATION.md](VALIDATION.md). Automated structural checks verify that 400 notes initially mount seven cards, maintain bounded mounted cards during scrolling and preserve selection after recycling. A 250-block note initially allocates 19 rich-text controllers in the test viewport. Hero flights contain no live Quill editor. These are measured workload reductions, not physical-device frame-rate claims.

The Android picker/optimizer/archive paths have native unit coverage; image round trips, local files, editor actions, previews and Firestore attachment ordering/retries/restoration/purge have Dart coverage. Security rules run against a local demo emulator. No phone was connected for this release, so actual GPU/frame-time measurements, the real document-picker interaction and live cross-device recovery remain to be checked on hardware.

![Dark image editor](visual-qa/1.0.26-image-editor-dark.png)
![Light image editor](visual-qa/1.0.26-image-editor-light.png)
