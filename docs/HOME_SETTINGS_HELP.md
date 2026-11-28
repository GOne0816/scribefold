# Home, Account & Settings, Help — 1.0.46

Included in **1.0.46 / Android2047**, built, verified and wirelessly installed in place. Settings/guide search, native report preview, retained Google session and Synced status passed phone checks. [Device report](device-qa/2026-11-10/usability-1.0.46.json).

## Home

- Clear app identity, large section title and account avatar. The avatar uses initials or a local-workspace icon without downloading photos.
- Search only finds notes. A labelled **Library** control opens Templates, Manage labels and Help & guides.
- Tap the sync badge for account/backup actions. Empty Notes offers immediate capture or a separate sample note; empty search/filter states retain Clear search and Reset filters.
- Existing pinned sections, bento, 48 px card fade, selection pill, grid caching and note transitions remain. Account/status changes update small Consumer widgets instead of remeasuring the grid. Locked, Archive and Trash navigation stays available.

## Account & Settings

Use the avatar or sync badge. Search groups by keywords, including **quote copy** or **last sync**. Existing switches remain directly accessible.

- **Account & backup:** identity, sync status, silent Retry, sign-in/sign-out and last confirmed sync. The account-scoped device timestamp survives offline states/restarts; the current sync status still describes pending changes.
- **Appearance:** Dark / Light / System and AMOLED.
- **Editor:** Quote/Callout copy preferences.
- **Security:** existing master PIN, fingerprint and recovery settings.
- **Data & export:** existing Markdown/image archive flow; Trash and protected plaintext are excluded.
- **Help & about:** guides, problem-report copying and actual installed version/build.

## Help and practice

**Library → Help & guides** or **Settings → Help & about** offers searchable guides for writing, gestures, tables/calculations, links, Details/logins, security/recovery, backup/restoration and labels/templates. **Note options → Help with this note** selects a relevant active/first-block guide. There is no forced tutorial or editing-mode switch.

The always-visible **Try it in a sample note** action creates a normal separate note in the current workspace, using fictional values and fresh IDs. It uses ordinary autosave/sync and can be deleted later. Existing notes are not copied or modified. Back returns to the guide. Workspace changes close the guide and stop pending navigation into a different account.

The editor pill stays icon-only. Existing tooltips name actions; tapping an unavailable tool explains its prerequisite without formatting, saving or opening the keyboard.

## Problem reports

**Report a problem** previews app version/build, device model, Android API, generic workspace type, sync state and an allowlisted error code. The user may enter reproduction steps and **Copy report** to share themselves. Nothing is sent automatically.

Automatic fields exclude account identities, note content, paths, logs, clipboard history, tokens, passwords, keys and recovery material. The read-only Android channel exposes only four installed-app/device fields and requires no new permission. Missing channels show Unavailable rather than guessed version information.

## Validation and setup

- **477 Flutter tests / 125 goldens pass**, without regenerating baselines in the final run: `/tmp/nexa-home-help-final-tests.log` (137 seconds).
- **41 Android tests pass**, including new version/allowlist and API26 cases: `/tmp/nexa-home-help-native-full.log`.
- Analysis clean: `/tmp/nexa-home-help-clean-analysis.log`.
- Eleven new tests cover capture/discovery, settings above the keyboard, account isolation, practice, contextual Help, disabled explanations and report privacy/copying. Four new Help captures and 34 intentional existing Home/settings/menu changes reviewed; 87 existing screenshots remain identical, including document rendering.
- Those were the initial source-stage results. Release 1.0.46 additionally passes 484 Flutter / 129 golden / 41 native tests and physical keyboard/Settings/Help checks. No new FPS, offline reinstall, recovery or photo-restore benchmark was run.

**Manual steps: none** for Firebase, Google provider, fingerprints, rules, permissions or existing data. No schema migration/dependency upgrade. 1.0.46 was installed as an update; sign-out, uninstall and data clearing are unnecessary.

## Previews

[Home dark](visual-qa/workspace-home-dark.png) · [Home light](visual-qa/workspace-home-light.png) · [Settings dark](visual-qa/workspace-settings-dark.png) · [Settings light](visual-qa/workspace-settings-light.png) · [Help dark](visual-qa/workspace-help-dark.png) · [Help light](visual-qa/workspace-help-light.png) · [Guide dark](visual-qa/workspace-guide-dark.png) · [Guide light](visual-qa/workspace-guide-light.png).
