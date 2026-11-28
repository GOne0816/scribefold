# Image viewer — Android 1.0.27

Tap an image in a note or version-history preview to open it full-screen. Pinch to zoom, drag to pan, or double-tap to switch between 2.5× and fit. The bottom pill offers zoom out/in (1–5×); tapping the percentage resets to fit. Rotation fits the image again. Close or Android Back returns to the note without changing its content, timestamp or Undo history.

The viewer carries the note’s accent and Dark/Light/AMOLED theme. Its short fade/scale transition and zoom animation respect Android reduced motion. Zoom uses the full optimized image rather than the small Home thumbnail; Home rendering and lazy scrolling remain unchanged.

## Share and save

- **Share image** opens the existing system share sheet with the image JPEG attached.
- **Save a copy** opens Android’s document destination picker. Choose a location and confirm; canceling makes no file and shows no success message. It saves a separate JPEG, rather than automatically adding it to the gallery. The app’s private image and the original imported photo remain unchanged.
- These actions export the existing optimized image, at most 1920 px on its long edge and 600 KiB. They cannot recover the original full-resolution photo.

The file is checked against its saved size and SHA-256 before opening either system action. Saves accept only private app-managed JPEG sources and copy on a native worker to the single chosen destination. Share/save actions are single-flight; save errors have retry guidance and feedback expires after three seconds. Switching accounts or purging the parent note closes the viewer. Offline viewing/export works for already-downloaded images; unavailable photos show Retry and keep export disabled.

Android uses `ACTION_CREATE_DOCUMENT`: no broad storage/gallery permission or new dependency is needed. [Android document access documentation](https://developer.android.com/training/data-storage/shared/documents-files).

## More compact image blocks

The top-right Replace image icon now has 55% opacity, with a 48×48 tap target. The separate **Text below image** button and its full row are removed. Select the image, then use the existing **+ → Text** command to insert a paragraph after it.

Images have 4 px above and 6 px below, retaining deliberate user-added spacing between blocks. An image at the end of the note does not apply a stored trailing gap. Long-hold reorder and swipe Copy/Delete still work; a hold does not open the viewer. Natural aspect ratio and 12 px rounded corners remain.

## Setup and delivery

No Firebase Console/config/rule change, dependency, new permission or manual source edit is required. Existing local files and owner-only cloud images keep the same format. Included in [Nexa Notes 1.0.27](../releases/Nexa-Notes-1.0.27-Android.apk), alongside Tables and Find inside a note. Install as Update without uninstalling; the app has not been automatically installed or uploaded.

Automated checks and reviewed synthetic-image screenshots are recorded in [VALIDATION.md](VALIDATION.md). Physical-phone zoom, document-provider saving and system sharing remain manual validation steps on your phone after updating. No file explorer was opened.


## 1.0.28 minimal control and protected photos

The replace control is a bare 15 px icon at 55% opacity with a small contrast shadow and a 48 px hit target. No filled background circle or separate text-below row is added. Encrypted notes decrypt images only within their active private session; leaving/backgrounding closes private viewers and clears session files. Explicit Share/Save creates a deliberate plaintext output. See [encryption usage and limits](LOCK_AND_ENCRYPTION.md).
