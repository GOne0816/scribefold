# Note motion and rendering — 1.0.36

Note text stays at its natural size when opening and closing. The card-to-document Hero/text scaling, full-page text fade and separate preview/editor handoff have been removed. A short **220 ms open / 180 ms close** movement translates the actual full-size page by only 2.5% of its height, with a repaint boundary and a fixed viewport clip. There is no animated font size, text reflow or scaled preview overlay.

The same editor/title/render objects remain in place throughout navigation. Rich-text controllers are still created only for the initial/visible block window, not the entire document. Closing keeps Home's ordering stable until the route has completed. Existing colors, note accents, AMOLED backgrounds, keyboard avoidance, selection/dragging and private-note lifecycle protection remain.

Home still uses its lazy bento layout, cached tile measurements/themes and bounded mounted cards. Existing card entrance, selection/pill transitions and the requested 48 px overflowing-preview fade remain. Android's Remove animations preference bypasses note movement and the other custom entrances.

## Home scrolling follow-up — 1.0.36

Overflowing Home previews retain their smooth 48 px bottom blend. On opaque card surfaces the renderer paints a small gradient/vertex-alpha overlay instead of allocating a ShaderMask offscreen buffer for the whole preview. It follows the actual animated card decoration and clips hidden text before painting. Fitting content remains fully opaque; general alpha-only previews retain a clipped mask fallback. The blend/gradient alignment is tested against the former mask, including a shifted preview.

Rich-text previews limit layout to enough lines to cover the visible card window plus one overflow line. The stored document is untouched. Tile list gutters measure the same first five blocks shown in the excerpt, and recycled cards skip entrance animation controllers/opacity/translation wrappers. The original initial card stagger, selection transitions, bento sizing and 1.0.35 note navigation remain.

Two baseline runs: 122/896 frames (13.62%) over the 8.33 ms stage budget; two final runs: 37/919 (4.03%). Pooled raster p90: 9.441 → 6.5 ms; UI p90: 2.127 → 2.314 ms. Measurements use the same 401 synthetic notes on the connected Samsung SM-S711B at 120 Hz, in the separate profile package. They establish a Home rendering improvement on that workload, not a universal FPS guarantee. [Raw samples and conditions](performance/1.0.36-home-scroll.json).

## Verification

**345 Flutter tests / 91 golden files pass; analysis is clean.** Eight Home fade captures were reviewed/refreshed for GPU alpha-rounding differences (maximum 2 channel values on plain/search previews and 5 on a few marked-text edge pixels). Settled document screenshots remain unchanged. New regressions verify visible-only text layout, preservation of full note text, no card ShaderMask layer, matching blend pixels and no recycled-card entrance tickers. Native code is unchanged; the prior 35 Android tests remain applicable.

The opening/closing regression samples the same paragraph render object and asserts its transform has unit X/Y scale on every sampled frame, with no FittedBox/Hero/full-page fade. It checks bounded layouts in both directions. The long-note test mounts the same actual editor before, during and after opening, with a small controller window and no late preview replacement. Color-from-first-frame tests cover Dark, Light and AMOLED; opening-frame captures were updated, while settled document/card styling remains.

Physical profiling uses an isolated profile-only **Nexa Bench** package with 401 synthetic notes, a 180-block mixed document, six open/close cycles and two scroll runs. It does not initialize Firebase or open production note/account files. The test window waits for app resume, keeps only its own foreground screen awake during the run and clears that flag when finished. Normal release builds exclude its Activity/channel and Dart entry point. [Reproduce the probe](../tool/performance/README.md).

Do not treat a locked/off-screen run with zero frames as a result. Flutter UI/raster frame timings are workload/device measurements, not a guarantee of zero display drops under all OS, content, network or thermal conditions. See the current release's [validation record](VALIDATION.md) for actual results and limits.

## Install

Install the new APK as **Update** without uninstalling or clearing storage. No code edits, Firebase Console/rules/SHA/config changes, new Android permission, dependency update or note migration is needed for this rendering correction. Existing master PIN/fingerprint behavior is retained.


---

## Historical implementation notes (superseded by 1.0.35)

# Smoother motion — Android 1.0.25

Opening and closing notes now scale a fixed editor viewport instead of reflowing rich text as the Hero rectangle expands. The overlay retains the note's own colors, including AMOLED, with a soft fade and corners that ease from the card radius into the document. Opening takes 320 ms and closing 240 ms.

Home cards have stable tile identities. Only newly encountered cards in the first ten positions of each grid receive an entrance; their 280 ms paint animation has a short, capped 20 ms stagger. Sorting, pinning, selection and returning to a filter do not replay existing card entrances. Cards have separate repaint boundaries. While the editor covers home, autosave continues normally without remeasuring/reordering the hidden grid for every edit. Home reads the latest notes again when returning, and clears its snapshot on an account change. Sync-status notifications update a separate indicator widget, keeping cloud notifications out of grid measurement too.

Editor and selection pill submenus use a 180 ms fade/slide. Outgoing controls cannot accept taps or expose duplicate accessibility actions during the transition. The editor capsule and home capture/selection capsule resize with the same curve; the fixed + remains outside the rail mask. Android's Remove animations accessibility setting skips these custom entrances, route transitions, capsule resizing and card-selection transitions. Capsule resizing bypasses AnimatedSize entirely in this mode to avoid a synchronous zero-duration layout assertion.

## Installation and manual steps

1. Install `releases/Nexa-Notes-1.0.25-Android.apk` as an **Update** over the existing installation. Do not uninstall, so local notes remain available.
2. Open a long note, switch pill submenus, then go back and select several cards. Typing, selection handles, drag/reorder and swipe actions keep their existing behavior.
3. Optionally enable Android Settings → Accessibility → Remove animations to check the reduced-motion path. The exact settings location varies by phone.

No Firebase setup, rules changes, new permissions, dependencies or code edits are required.

## Verification and limits

The same layout-counter regression with the old Hero measured **16 document layouts in 16 sampled opening frames**. The fixed implementation measured **0 additional layouts in those forward frames**, and **1** in the sampled reverse interval. This isolates layout work; it is not an FPS benchmark. The regression allows at most two endpoint layouts per sampled interval.

Tests also cover paint-only card staggering, interruption by reduced motion, card state through sorting, hidden-route updates, returning to the latest saved data, disabled outgoing submenu taps, immediate reduced-motion navigation, fixed leading-button clipping during capsule expansion/collapse, and exact note colors through Dark/Light/AMOLED opening. Existing editor, gestures, keyboard, persistence and sync tests remain in the full suite.

The three changed opening snapshots were reviewed. Settled-screen baselines are unchanged. No Android device was attached during this update, so actual GPU/frame timings and the feel of long documents on the phone remain to be checked in profile/release mode. The bento grid still eagerly builds the filtered collection; this update removes repeated hidden work rather than introducing grid virtualization.

![Opening in Dark](visual-qa/1.0.25-opening-dark.png)
![Opening in Light](visual-qa/1.0.25-opening-light.png)
![Opening in AMOLED](visual-qa/1.0.25-opening-amoled.png)

Final verification: **230 Flutter tests pass**, static analysis is clean, and the 1.0.25 arm64 APK passes package, update-signature, permission/resource and integrity checks. See [full validation](VALIDATION.md).


## 1.0.28 follow-up

Immutable base/paper ThemeData is cached by normalized accent/brightness/AMOLED. Home caches filtered/ordered lists, and stable bento delegates preserve cached geometry across status/selection rebuilds. Existing long notes defer rich-text/controller construction until the Hero flight completes; new empty drafts remain immediately editable. Hero destination premeasurement is handled without treating its temporary completed animation as a settled route. Opening/closing use 280/210 ms with animations retained. Widget measurements are in [validation](VALIDATION.md); physical phone FPS is unverified.
