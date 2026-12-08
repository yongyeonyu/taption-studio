# KAOSRC1208: typed search in the kaomoji picker

Owner decision 2026-12-08 (relayed by the project thread): add a search by
typed characters to the kaomoji picker (`FEAT-029`), over kaomoji text, tags
and category names, and over name and tags on the Text Art tab. Typing the
search word must not end subtitle editing; the pick must land at the original
caret of the original line with the edit kept. If focus constraints make a
stable search field impossible, do not force one: report alternatives.

## Cause

The picker opens while a subtitle is being typed and lives in a never-key
overlay window. Any second text field must become first responder to receive
keys; the subtitle's text view then resigns, and the editor treats that as the
end of the edit session (`SubtitleMultilineTextInputView` blocked resign →
software-keyboard Hide). The retention state machine in
`EditorTextInputNavigationController` is tuned on devices, and a field that
borrows the keyboard and gives it back cannot be proven in the simulator. A
Korean keyboard also cannot be redirected to another view without that view
being the responder.

## Solution

No second field. The subtitle's own text view keeps the keyboard:

- When the picker opens it takes an anchor: the text before and after the
  caret (`KaomojiPickerSearchAnchor`).
- What is typed between those two halves since is the search word
  (`KaomojiPickerSearchPolicy.typed`). It is typed into the subtitle and shown
  in the picker's tag row next to the magnifier (prompt: "Type to search" /
  "입력해서 찾기"). The view re-reads on `UITextView.textDidChangeNotification`.
- A moved caret, a deleted anchor, a line break or more than 24 UTF-16 units
  is not a search word; the anchor restarts at the caret.
- Matching (`PickerSearchText`): case-insensitive, every space-separated term
  must be found in the kaomoji text, a tag or a category name (data or
  displayed); text art: name, tags, category names. Hangul is compared by
  jamo, so a syllable still being composed already matches: "고야" and "고양ㅇ"
  find 고양이, "공" and "톢" find 고양이 and 토끼 (a final consonant is also tried
  as the next syllable's initial), a lone "ㄱ" filters nothing.
- A pick replaces the typed range with the kaomoji or art
  (`insertSoftwareKeyboardSnippet(_:for:replacing:)`,
  `insertSoftwareKeyboardArt(_:for:replacing:)`): marked text is committed
  first, the range is validated against the current text, and the same
  `insertText` path as before keeps focus and synchronises the edit state.
- While a word is typed the tag chips hide; categories and tag chips work as
  before when nothing is typed. No project schema, setting or stored state.

Files: `Core/Engine/Policy/KaomojiPickerSearchPolicy.swift` (new),
`KaomojiLibrary.swift`, `FeaturePhoneArtLibrary.swift`,
`UX/Release/EditorTextInputNavigationController.swift`,
`UI/Release/Features/KaomojiPicker/KaomojiPickerView.swift`,
`UI/Release/SubtitleKeyboardToolbarOverlay.swift`,
`UI/Release/EditorCanvasView+SoftwareKeyboardToolbar.swift`,
`Language/screens/kaomoji.json` and the generated catalog and
`en`/`ko` strings.

## How it differs from a search field

- The search word is visible in the subtitle, the list row and the player
  preview until the pick replaces it.
- Closing the picker without a pick leaves the typed word in the subtitle
  (nothing the user typed is deleted by the app).
- There is no field to tap; the picker says "Type to search".

## Acceptance criteria and evidence

Simulator `claude-ipad` (iPad, iOS 27.0), Debug, worktree at `fff024100` plus
this change. No physical device.

| Criterion | Evidence |
|---|---|
| Typing the search word keeps the subtitle in editing | UI test: keyboard up and picker open after typing; unit: text view stays first responder |
| Search over kaomoji text, tags, category names | `kaomojiSearchFindsByTagTextAndCategoryWhileComposing()` |
| Text art search over name, tags, category | `artSearchFindsByNameTagAndCategory()` |
| Pick lands at the original caret of the original line, edit kept | `pickAfterTypedSearchLandsAtTheOriginalCaretAndKeepsEditing()`, `pickAfterTypedSearchReplacesAHangulSyllableStillBeingComposed()`, `artPickAfterTypedSearchReplacesTheWordAndKeepsItsOwnLines()` |
| A stale range changes nothing | `pickWithARangeOutsideTheTextIsRejectedAndChangesNothing()` |
| Tag chips remain | UI test asserts a chip before typing; existing art test picks by `#2ch` |
| Copy in English and Korean | `searchPromptIsAuthoredInEnglishAndKorean()`; `build_localization.py check` |

Runs (`ios/Reports/KAOSRC1208/`):

| Run | Executed | Passed | Failed | Skipped |
|---|---|---|---|---|
| `unit-02.xcresult`: `KaomojiPickerSearchPolicyTests` 10, `SubtitleSoftwareKeyboardToolbarTests`, `KaomojiLibraryTests`, `KaomojiSRTRoundTripTests`, `KaomojiTextProtectionTests`, `KaomojiPickerPanelPlacementPolicyTests`, `FeaturePhoneArtCueTests`, `FeaturePhoneArtAllArtsTests`, `SubtitleKeyboardToolbarPlacementTests` | 64 | 64 | 0 | 0 |
| `ui-01.xcresult`: `KaomojiArtPickerUITests` (`testTypedWordSearchesAndThePickReplacesIt`, `testTextArtAndKaomojiGoIntoTheSubtitleBeingTyped`) | 2 | 2 | 0 | 0 |
| `nofix-01.xcresult`: range replacement and final-consonant carry disabled | 64 | 59 | 5 | 0 |

- `unit-01` failed 2 of 64: `String.contains` compares whole characters, so a
  half-typed syllable did not match; `PickerSearchText` now compares Unicode
  scalars. One expectation of mine ("달" finds 닭고기) was wrong and removed.
- `nofix-01` failures: the three pick tests and the two composing-match tests.
- UI test screenshots: `shots/search-01…04` (word shown beside the magnifier,
  7 cat kaomoji for "고양이", "모나" art found by name, word replaced by the pick).
  The UI test types whole strings; it does not go through a Korean keyboard's
  composition.

## Remaining gates

- iPad (in `ACTION_ITEMS.md`, "KAOSRC1208 typed kaomoji search"): Korean
  software keyboard composition while the picker is open, pick in the middle
  of a line, Undo granularity (typed word and pick are separate edits),
  the word showing in the preview while typed, dictation and suggestion-bar
  input, light/dark, VoiceOver.
- Owner choice: keep this inline search, also remove the typed word when the
  picker closes without a pick, or build a real search field (needs changes to
  the focus retention state machine and device validation).
- Help copy: `docs/help_backlog.md` "카오모지 피커"; app Help not edited.
- Hardware keyboard: no toolbar, so no picker (unchanged).
