# RELEASE v01.03.21

Release app version: `01.03.21`
Document version: `01.03.21-ios`
App build number: `353`

Status: `KEYBOARD_HIDE_CARET` / `INTEGRATED` / `NOT_UPLOADED`

## Scope (keyboard hide / document-end caret contract integration)

- fix(editor-keyboard): the focus-acquisition shield that had settled alone on the
  keyboard-retention responder no longer blocks an explicit software-keyboard hide.
  A clockless blocker (a shield with no active navigation/transfer/vertical target,
  sitting only on the retention responder) is now treated as dismissable, so the
  user-initiated hide exits editing instead of being re-armed. See
  `EditorTextInputNavigationController.isLoneFocusAcquisitionShieldSettledOnRetentionResponderForKeyboardHide`.
- fix(editor-caret): a pending document-end caret is deferred while the target
  text is empty; the caret is applied only once the text view holds real text and
  is first responder (`applyPendingDocumentEndCaretIfNeeded` from
  `SubtitleMultilineTextInputView` update; empty-text defer path logs
  `document_end_caret_deferred_empty`).

## Integration provenance

- Product/test surface integrated from `origin/dex/keyboard-hide-caret`
  (product/test SHA `62476d9a5`) onto latest `main`. The four integrated files
  (`SubtitleMultilineTextInputView.swift`, `EditorTextInputNavigationController.swift`,
  `EditorTextInputNavigationControllerTests.swift`, `TaptionUITests.swift`) had a
  0-file intersection with main's 351/352 advance, so the product merge is clean.
- Version bumped `01.03.20 (352)` -> `01.03.21 (353)` (patch +00.00.01, build +1)
  per the new-install increment rule.

## Needs Dex device verification

- Install `01.03.21 (353)` on the designated iPad, readback bundle
  `com.taption.app 01.03.21 (353)`, and re-run the physical software-keyboard
  playback/drag/explicit-hide contract XCUI (1 case). The retained physical iPad
  `62476d9a5` 1/1 PASS is the standing contract truth; the simulator XCUI is a
  known soft-keyboard harness limitation, not a product FAIL.
