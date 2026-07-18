# RELEASE v01.03.27

Release app version: `01.03.27`
Document version: `01.03.27-ios`
App build number: `359`

Status: `KEYBOARD_FLICKER_FIX` / `DEX_DEVICE_VERIFY_PENDING` / `NOT_UPLOADED`

## Scope (KPD deep-research follow-up, rebased onto 358)

Single targeted fix on top of `01.03.26 (358)`: eliminate the iPad soft-keyboard
flicker (`keyboardWillHide → keyboardWillShow`, ~498→0→498) on row-to-row
transitions in the subtitle editor. Distinct file/path from 356 one-press-dismiss,
357 UI B1/B2/C, and 358 XCUI keyboard fixture. Originally staged as 357; rebased
357→358→359 as Dex landed successive owner-UI/XCUI versions directly on main.

Directly complements Dex's 358 XCUI harness: the fix removes the transient hide in
`testLandscapeEditModeScrollVirtualizesFocusedRowThenRowTapTransfersKeepingKeyboard`
(row-tap transfer keeps keyboard, no hide/recreate) — that harness should verify
this fix once both are on the same tree.

### Root cause (deep-research 07-18, device log + Apple UIResponder/inputView docs)

On iPad the soft keyboard follows the first responder — `become` animates it in,
`resign` animates it out. During a row transfer the incoming responder becomes
first responder (async) while `SubtitleMultilineTextInputView.updateUIView` ALSO
synchronously resigned the outgoing `UITextView`, opening a first-responder gap
before the async become lands → keyboard animates OUT then back IN = the flicker.

### Fix

`SubtitleMultilineTextInputView.updateUIView` gates the outgoing resign on
`keyboardNavigationController.pendingSubtitleEditorTransferTargetID != nil`:
- transfer in flight (the flicker window) → SKIP the sync resign; UIKit auto-resigns
  via the incoming become-first — no gap, no flicker.
- no transfer (terminal blur / explicit hide / dismiss) → resign unchanged, so the
  356 one-press dismiss is untouched.

Emits `representable_resign_deferred_for_transfer` when the resign is skipped.

Files: `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift` (resign gate).
Not touched: `EditorCanvasView*`, `EditorTextInputNavigationController`,
`KeyboardNavigationOverlayPolicy`, and all 356/357/358 files.

### Housekeeping
- `TaptionTests.versionMatchesCurrentReleaseCheckpoint` refreshed to `01.03.27
  (359)` (still stale at `01.03.20 (352)` on main; not in the run set due to the
  `Import.swift:677` suite crash).

## Verification
- KPD: version gates `01.03.27 (359)` ×8/×8 + `AppVersion`; flicker applies clean
  on 358 (no overlap with 356/357/358 files).
- Dex (PENDING): build + iPad install/readback `com.taption.app 01.03.27 (359)`;
  device: (1) row→row caret moves no longer flicker the keyboard; (2) REGRESSION
  356 one-press dismiss still one press; (3) REGRESSION 355 play→stop, 356
  scroll-retention, 357 UI, 358 XCUI fixture unchanged. Do NOT run full
  `TaptionTests` (`Import.swift:677`).
