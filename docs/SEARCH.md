# Better search — unreleased, 7 November 2026

Use the existing home search field. Search works locally on the current account's downloaded notes, including offline. No setup or additional cloud service is required.

## Usage

| Input | Behaviour |
| --- | --- |
| `budget train` | Both words must occur, in either order, anywhere in the title, current body or labels. |
| `"new york" travel` | The phrase “new york” must remain together; “travel” may occur elsewhere in the note. Repeated spaces/newlines are normalized. An unfinished opening quote also searches its current phrase. |
| `योजना 🚀` | Hindi and emoji are preserved. Case, smart quotes/apostrophes and typographic dashes are normalized. |
| `C++ [v2]` | Punctuation is literal; the input is not a regular expression. |

Search matches partial words. It does not perform spelling correction, accent removal, stemming or semantic/AI matching. Repeating the same query term does not change ranking.

Results are scored for relevance: exact/prefix title matches receive a boost, then title, label and body terms contribute to the score. Recent edits break equal scores, followed by a stable note ID. During search, one results section replaces the Pinned/Other split so a pinned body-only match does not bury a stronger title match. Pin icons remain visible. Clear search restores the usual pinned-first layout and content-based bento cards.

A result count names the current section. **Notes searches active notes, Archive searches archived notes, and Trash searches recoverable deleted notes.** The query stays in place when switching sections; purged notes never appear. Pinned, Tasks and label chips continue to narrow the candidates. There is no automatic search across other accounts or all three sections.

Cards highlight matching title/body/label text with the existing note palette. If a match occurs beyond the first five blocks, a short contextual excerpt replaces the ordinary body preview during search. A matching later label is shown instead of always showing the first label. The excerpt chooses a window containing more query terms when possible, collapses blank lines and protects emoji surrogate pairs. Long previews retain their bottom fade. Auto card height measures the excerpt; manual card sizes remain stored and unchanged.

Opening a result opens the normal full note. Search excerpts/highlights do not modify note text, formatting, gaps, labels or timestamps. Search does not yet scroll the editor to each match or search old version-history snapshots.

## Keyboard, selection and privacy

- Press the keyboard's Search action or drag the home page to dismiss the search keyboard. Opening a note and starting a multi-selection also dismiss it.
- Clear search removes only the query. An empty result offers **Reset filters** separately when a chip filter is active, so the query can be retained.
- Changing the query or a filter clears selection, preventing a bulk action on notes that have become hidden. Search input is read-only while a bulk save is in progress.
- Switching accounts clears the query, selection, filters and normalized cache, returning to Notes. Queries are not persisted or uploaded.
- Matching fields are cached in memory across keystrokes and refreshed when note objects change. Purged/removed notes are evicted; clearing search releases the index. Live local/synced edits update current results.

## Implementation and validation

The modules are `search_query.dart` (literal terms, Unicode-aware highlights and excerpts), `note_search.dart` (cache/ranking), and `search_highlight.dart` (display). They reuse the existing note lifecycle, cards and sections. The Note model's `matches` method follows the same multi-term rules. No dependency, note schema, Firebase query/rule/index, Android-native file or package-version change is required.

- Full `flutter test --no-pub`: **123 tests passed**, comparing existing and new reviewed golden screenshots normally, without regeneration in the final run.
- `flutter analyze --no-pub`: no issues.
- **11 domain tests** cover cross-field AND/phrase matching, stable relevance ordering, multilingual typography/punctuation, original highlight offsets/overlaps, deep excerpts and long gaps, unchanged note JSON, cache refresh/purge/account clearing and later-label matches.
- **7 widget tests** cover dark/light result captures, ordering/highlights/deep excerpts, editor opening and query restoration, section boundaries and Trash restoration, combined filters/recovery controls, clearing hidden selections, account isolation, live edits and narrow screens at 150% text size.
- Reviewed `test/goldens/search-dark.png` and `search-light.png`. Existing golden baselines were not regenerated for this feature.
- A synthetic Dart VM workstation smoke check indexed **1,000 notes / 3,480,800 body bytes** and ran 18 mixed queries. One run measured about 367 ms for a cold index and 44 ms average for warm matching/excerpt generation. These include JIT effects, exclude Flutter layout, and are not release-phone latency or frame-rate guarantees. The existing eager home grid remains intended for a personal note collection.
- Native code and cloud configuration are unchanged; prior native/rules test results are not claimed as rerun here. Existing arm64 APK remains 1.0.8+9, SHA-256 `9ee3473df9bd75a9bfd02d42570d13f3a3eeea13f930cdf11f3164c88d4dc83b`.

## Manual setup and remaining phone checks

**Manual setup: none.** No Firebase Console work, sign-in change, API key, index, paid service, migration or code edit is needed. No APK was built, installed or uploaded; the installed phone app needs a future requested update to gain these improvements.

After that update, use disposable notes to verify:

1. Search two words stored in different parts of a long note, including text beyond its first five blocks. Confirm the matching excerpt opens the complete original note.
2. Try a quoted phrase, Hindi/emoji, a label-only match and Pinned/Tasks chips. Clear the query and reset filters independently.
3. Keep the query while switching Notes → Archive → Trash. Restore only a disposable Trash result; permanently deleted notes must stay absent.
4. While offline, search notes already cached on the phone. Search cannot find notes that have never downloaded to that workspace.
5. Change Google accounts with a query/selection active and confirm both clear. Check the actual keyboard's Search action, scroll dismissal and large-font layout.

Physical Android verification remains pending because this milestone deliberately did not build/install an APK. Existing unrelated installed-1.0.8 gesture and two-device checks remain recorded in `RELIABILITY_QA.md`.
