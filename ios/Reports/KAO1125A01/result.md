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
