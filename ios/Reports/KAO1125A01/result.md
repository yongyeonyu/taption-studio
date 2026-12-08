# KAO1125A01: kaomoji picker for subtitle text (FEAT-029)

Bridge directive `pickle-bridge/inbox/2026-11-25-1017-kaomoji-picker.md`
(owner 2026-11-25: "카오모지 이거 좋다. 싹 다 검색해가지고 자막에 바로 추가할 수
있게 사용자가"). Owner chose on 2026-11-28 to register it in the action
items and start the implementation.

## Constraint found before building

A picker with a search text field cannot work while a subtitle is being
typed. With the software keyboard, `SubtitleMultilineTextInputView` blocks
any unrelated resign of the subtitle text view. A blocked resign is then
classified as the user pressing Hide, so the edit session ends
(`shouldBlockKeyboardResignDuringNavigation` →
`classifySoftwareKeyboardDismissFromResponder` →
`commitAndExitSubtitleEditing(.softwareKeyboardHide)`). No existing popup
with its own text field gives focus back to the same subtitle.

So the picker has no text field. You browse by category, and you search by
tapping one of the category's most-used tags. A tag filters across every
category.

## Solution

- Data: `Core/Engine/Policy/KaomojiLibrary.swift`.
  - Decodes the bundled `KaomojiLibrary.json` v2: 452 single-line items in 10
    categories.
  - Drops empty or multi-line items.
  - Provides exact tag filtering, popular tags per category, and a free-text
    match that is not used in the UI yet.
- Toolbar:
  - The floating software-keyboard toolbar gets a sixth, icon-only button
    (`face.smiling`). The toolbar is now 306 × 56 pt.
  - The button's meaning is in its accessibility label and hint, and in Help
    slide `help-subtitle-editing-slide-6`.
- Picker: `UI/Release/Features/KaomojiPicker/KaomojiPickerView.swift`.
  - It opens in the toolbar's existing never-key overlay window, so the
    subtitle text view keeps first responder.
  - `KaomojiPickerPanelPlacementPolicy` places it above the toolbar, or below
    it, inside the safe bounds and never over the toolbar.
  - It closes when you lift the toolbar to move it, or when the toolbar is
    disabled.
  - VoiceOver reads an item's tags, not its glyphs.
- Insertion: `EditorTextInputNavigationController.insertSoftwareKeyboardSnippet`.
  - It inserts at the caret or over the selection, with the same guards as the
    toolbar actions.
  - The insert is plain subtitle text: no project schema or new state.
  - The picker closes after one pick.
- Attribution: `ThirdPartyNotices/fontvibe-kaomoji-CC-BY-4.0.txt`. It carries
  the dataset's pinned revision, the NOTICE credits including the MIT notice,
  and the CC BY 4.0 legal code. It is registered in `HelpNoticeCatalog` and
  the notice index.
- Copy: new `Language/screens/kaomoji.json`, 18 English and Korean entries:
  button label and hint, picker chrome and 10 category names.
- Docs: `boundaries/editor-ui.md`, `CODEMAP.md`, `ACTION_ITEMS.md`
  (`FEAT-029`, `FEAT-030`), `test.md`.

## Acceptance criteria

1. While typing a subtitle with the software keyboard, the toolbar's smiley
   opens the picker. The keyboard and caret stay.
2. A category tap lists that category. A tag tap lists every item with that
   tag.
3. A pick inserts at the caret (or over the selection) of the same subtitle,
   the picker closes, and typing continues.
4. Every bundled kaomoji survives SRT export and import unchanged.
5. The panel stays inside the safe bounds and never covers the toolbar.
6. The CC BY 4.0 attribution is reachable from Help's open-source notices.

## Evidence

Simulator iPad Pro 13-inch (M5), iOS 27.0, Debug, `dd-sim`, build lock held.

- run1 (`run.sh run1`): 12 suites, 191 tests, 5 issues.
  - Every new kaomoji test passed: library load and decode, empty-query,
    tag, text and category search, SRT round trip of all 452 items, snippet
    insert and its guards, button icon and copy, placement above/below and
    edge clamping. The 306 × 56 toolbar frame, the notice catalog
    (11 definitions, every file loads from the bundle) and the open-source
    Help test also passed.
  - One failure was mine: `shrinksToTheTallerSideOrRefusesWhenNothingFits()`.
    The fixture had more room below than above, so the policy correctly
    opened below. The fixture was fixed to 236 pt above / 200 pt below.
  - Three failures are in copy this change does not touch:
    - `helpPrivacyPolicyContainsCanonicalOwnerAndRetentionFields()` wants a
      "mail composer closes" sentence that is absent at HEAD and before
      `cc22ca62e`; it predates this change.
    - `helpTimelineNavigationMentionsCanvasZoomAndTouch()` and
      `directAvatarImportValidationFailureUsesLocalizedDetailedReason()` fail
      on Korean copy. The likely cause is the Korean copy commit `cc22ca62e`,
      but that was not proven.
    - This change touches only Help slide `help-subtitle-editing-slide-6`
      and new `kaomoji.*` / `editor.keyboard.kaomoji*` keys.
- run2 (`run2.sh run2`): placement, Help and localization suites, 40 tests.
  The fixed placement test passes; the same three unrelated failures remain.
- The new tests call new symbols, so they do not compile without this change.
- `build_localization.py write` then `check`: catalog and generated resources
  match.
- Not run: a rendered screenshot of the picker. Simulator input needs the
  owner's approval, and no UI test drives the software keyboard toolbar.

## Remaining gates and limits

- iPad: the `test.md` KAO1125A01 box. Simulator and unit evidence do not
  close it.
- With a hardware keyboard the toolbar, and so the picker, is not shown. This
  is the existing toolbar rule.
- Search is by tag chips only. Tags are Korean; an English UI shows Korean
  tags.
- Licensing: the dataset repository's license is CC BY 4.0 (checked through
  the GitHub API, revision `475873ef`). Items it lists from IME dictionaries
  and other collections are treated by the dataset as folk tradition with no
  identifiable author. The 15 `fusion` items were written by Pickle. An owner
  or legal read of that position is open.
- `FEAT-030` (multi-line feature-phone art) is not started; it needs the
  owner's monospaced-font choice.
- Not done: commit, version cut, install, upload.

## 2026-12-08: bridge closeout, bracket warning and ellipsis rule

The coordinator asked for the directive to be implemented. It already was:
the picker merged on 2026-11-28 (`25ba5375e`) and shipped from build 377, and
the directive had simply never been answered or moved out of `inbox/`. So this
pass checked the directive's points against current `origin/main`
(`278cffd8b`) and fixed what did not hold.

### Cause

- Directive point 3 asks that bracket checks leave kaomoji alone.
  `SubtitleLintEngine.containsBracket` reported any `()[]{}`, so 369 of the
  452 bundled kaomoji raised "Contains a bracket ... remove it unless the
  bracket is intentional" on the caption they were picked into.
- The optional ellipsis hygiene rule (`ellipsisAsThreePeriods`, off by
  default) rewrote the `…` or `....` inside 5 kaomoji, for example
  `(×_×)…▱` to `(×_×)...▱`. The other three rules change none of the 452.
- No rule auto-corrects brackets; there is no bracket-balance fixer in the app.

### Solution

- `KaomojiTextProtection` (in `Core/Engine/Policy/KaomojiLibrary.swift`) finds
  the bundled kaomoji inside a text, longest first and without overlap.
- The bracket warning looks at the text with bundled kaomoji removed. A typed
  bracket, or a face the library does not carry, is reported as before.
- The ellipsis rule runs on the text between kaomoji only.
- Nothing else changed: picker, insertion, SRT, notices and copy are as merged.

### Acceptance criteria

1. No bundled kaomoji, alone or inside a caption, raises the bracket warning.
2. `(웃음)` or `[박수]` beside a kaomoji still raises it.
3. Every bundled kaomoji is unchanged by all four hygiene rules together; the
   text around it is still fixed.
4. Every bundled kaomoji survives SRT export and import (existing test).
5. The CC BY 4.0 notice loads from the app bundle (existing test).

### Evidence

Simulator `claude-ipad`, iOS 27.0, Debug, worktree
`/Volumes/TaptionScratch2/KAO1125A01/wt` on `278cffd8b` plus this change,
DerivedData on the request's own image `/Volumes/KAO1125A01`, build lock held.

- `nofix` (protection disabled by one probe line, since removed): 65 tests in
  9 suites, `KaomojiTextProtectionTests` failed all 5 tests with 773 issues
  (369 kaomoji flagged alone and 369 in a caption, 5 kaomoji changed by
  hygiene in three placements each); the other 8 suites passed.
- `fix`: 65 total, 65 passed, 0 failed, 0 skipped (`fix.xcresult`).
  Per suite: `KaomojiLibraryTests` 6, `KaomojiSRTRoundTripTests` 1,
  `KaomojiTextProtectionTests` 5, `KaomojiPickerPanelPlacementPolicyTests` 4,
  `SubtitleLintEngineTests` 12, `SubtitleTextHygienePolicyTests` 12,
  `SRTParserTests` 8, `SubtitleSoftwareKeyboardToolbarTests` 16,
  `HelpContentTests/appBundleLoadsEveryThirdPartyNotice()` 1.
- Two earlier attempts produced no test evidence and are kept beside the
  report: `failed-resolve` (the worktree lacked the `finalier-kit` link) and
  `failed-enospc` (the new sparse bundle could not grow during a link step;
  its backing store was pre-grown before the rerun).
- `git diff --check` and `validate_documentation.py` passed.
- Not run: the whole suite, UI tests, any device.

### Remaining gates and limits

- iPad hand check: the KAO1125A01 box in `ACTION_ITEMS.md`, now including the
  bracket-warning case. The change is in source after the 388 cut, so it needs
  the next build.
- Search stays tag chips with no typed search (the focus constraint above).
  Whether a typed search is wanted is the owner's choice.
- Owner or legal read of the dataset's folk-tradition position: still open.
- `ART1125A01` is also already implemented (`ios/Reports/ART1125A01/result.md`);
  its directive is still in `inbox/` and was not touched here.
- Help text was not edited; notes are in `docs/help_backlog.md`
  ("카오모지 피커"). The current Help sentence says "search", the picker
  offers tag chips.
