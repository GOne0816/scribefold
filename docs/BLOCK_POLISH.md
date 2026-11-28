# Code, quotes, copying and list layout — 1.0.15

The existing violet/cyan/pink/amber/blue palette stays in use in dark and light mode.

Code has a quiet header with a line count, a 44 px copy target, a thin divider and a comfortable inset. Copy removes only Quill's required terminal newline, preserving actual code indentation, blank lines and trailing spaces. Quotes have a soft accent gradient, thin border, opening quotation mark and an inset for multiline writing. These frames are shared by the editor and read-only version preview; copying a version does not restore or modify it.

## Email and password quick copy

For current builds, prefer **+ → Login details**: actual input fields, compact rows and a Find login search. See [Login details](LOGIN_DETAILS.md). The labelled-Callout behavior below is retained for older notes; its copy controls are now small icons in the header.

Write one labelled pair inside a Callout, for example:

```text
Email: demo@example.test
Password: sample-only
```

Two buttons appear: Copy email and Copy password. Username/Login labels work too. Each copies only its own value. Duplicate account/password fields are considered ambiguous and show an ordinary Callout instead; use a separate Callout for each pair. Unlabelled text is not guessed to be a password. Existing Callouts gain the buttons when their labels match; no conversion or new schema is required.

The field separator consumes one optional formatting space after the colon. Additional spaces and trailing password spaces are preserved. Code and credential copying never modifies stored note text. Copy confirmation and retry feedback stay inside the button and reset after two seconds, preserving editor focus and selection. Failures do not produce a popup over the pill or expose the copied value in a message. The Android sensitive-copy channel marks the ClipDescription before copying and reports errors instead of falling back to an unmarked copy. Implementation follows [Android's sensitive-content clipboard guidance](https://developer.android.com/develop/ui/views/touch-and-input/copy-paste). The flag concerns clipboard presentation; it does not add encryption to note storage.

## Lists

A shared measured marker gutter replaces the mismatched 22 px child indent and 28 px list prefix. Markers are right-aligned and do not wrap. The gutter grows for larger ordinals and accessibility text sizes. A plain child paragraph aligns with its parent's text, and a nested list marker begins at that same child column. On unusually deep/narrow lists, indentation compresses so text retains a usable width. Editor, history and home preview use the same rules at their respective font sizes. Numbering, depth, custom spacing and persisted note JSON are unchanged.

## Manual steps

Install the supplied APK as an Update over the existing app. No uninstall, new permissions, Firebase changes or code edits are required. Add Email:/Password: labels to an existing unlabelled Callout if you want its quick-copy buttons. Actual phone appearance and clipboard presentation should be checked after updating; the automated checks use fixtures and Android unit tests.
