# KAOCLR1208: search word removed when the kaomoji picker closes without a pick

Owner decision 2026-12-08: keep the KAOSRC1208 search (the word typed on the
subtitle keyboard is the search word) and remove that word from the subtitle
when the picker closes without a pick.

## Cause

KAOSRC1208 reads the search word from the subtitle being typed. A pick replaced
the word, but closing the picker (close button or the toolbar button) left the
word in the subtitle and the user had to delete it by hand.

## Solution

- `KaomojiPickerSearchPolicy.rangeToRemoveOnClose(since:text:selection:)`:
  the range typed since the picker opened, or nil when nothing was typed, the
  caret left the typed run, or the text before/after the anchor changed.
- `KaomojiPickerView` reports its search anchor to the overlay
  (`onSearchAnchorChange`).
- `SubtitleKeyboardToolbarOverlay` keeps the anchor while the picker is open,
  clears it on a pick, and on an open -> closed change without a pick asks the
  editor to remove the range (`onRemoveKaomojiSearch`).
- `EditorTextInputNavigationController.removeSoftwareKeyboardTypedSearch`:
  same target/range guards as the snippet insert; ends a Hangul composition
  (`unmarkText`), selects the range and deletes it through the text view, so
  it is an ordinary text edit of the editing session (no separate undo path).
- Text and caret from before the picker opened are untouched: only the run
  between the anchor and the caret is removed, and the caret ends at the
  anchor.

## Acceptance criteria and evidence

| Criterion | Evidence |
|---|---|
| Only the word typed after opening is removed; earlier text and caret stay | `KaomojiPickerSearchPolicyTests` 3 new tests; `SubtitleSoftwareKeyboardToolbarTests/closingWithoutAPickRemovesTheTypedWordAndRestoresTheCaret` |
| Closing during Hangul composition | `closingWithoutAPickRemovesAHangulSyllableStillBeingComposed` |
| Stale target or bad range changes nothing | `typedSearchRemovalRejectsStaleTargetsAndBadRanges` |
| Close button and toolbar button in the running app, keyboard stays, typing goes on | `KaomojiArtPickerUITests/testClosingWithoutAPickRemovesTheTypedWord` |
| Pick still replaces the word (no regression) | `testTypedWordSearchesAndThePickReplacesIt`, `testTextArtAndKaomojiGoIntoTheSubtitleBeingTyped` |

Runs (simulator `claude-ipad`, logs beside this file):

- `unit-01`: 70 tests in 9 suites passed.
- `ui-01`: 1 of 3 passed; two failed at "Picker did not open/reopen" while the
  machine load average was above 100 (another build running). `ui-02`, same
  source, lower load: 3 of 3 passed.
- `nofix-01`: removal disabled in the policy and the controller: 5 issues,
  the policy close test and both controller close tests fail. Source restored
  afterwards (diff hash equal to the one taken before the probe).

## Remaining gates

- Physical iPad: close with the close button and the toolbar button after
  typing Korean with the system keyboard, then undo once (checklist item in
  `docs/planning_queue/ACTION_ITEMS.md`).
- Known limit: when the picker closes because editing itself ended (the text
  view is no longer the first responder), the word is not removed.
- Undo is not asserted separately: the removal is a normal text-view edit in
  the same editing session, like deleting the word by hand.
