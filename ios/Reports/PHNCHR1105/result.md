# PHNCHR1105 — iPhone bottom menu, duplicate undo/redo, More icons

## Cause

- Undo appeared in three places on iPhone portrait (pill, key column, tab row), redo in two.
- Tab row quick icons had a 28 pt slot and a different glyph size than the tabs.
- More sheet: Video Export and Export Project shared one icon; Video and Media Manager looked alike; wide symbols overflowed the slot.
- `CompactPopupSegmentedControl` truncated titles on iPhone (Auto Caption tabs).
- Style alignment row was 364 pt wide on a narrower panel, which pushed the Bold toggle past the edge.
- Open Files and Video Export used the fixed 300 pt iPad card.
- Regression from this work's first pass, found on iPhone 18: phone landscape has no key column, so removing the tab icons left no visible undo or redo there.

## Solution

- Portrait undo and redo stay in the key column; landscape keeps both in the tab row. The pill keeps undo only while the keyboard covers that column (not observed in this run, see limits).
- Tab row: five tabs, Save, Export, More in equal slots with one glyph treatment.
- More sheet: distinct icons, thin glyphs fitted to a square slot.
- Segmented control: equal segments when titles fit, otherwise a scrolling row that keeps the selection in view.
- Compact alignment buttons 64 pt; the compact Bold toggle has an 8 pt inset from the panel edge. Open Files and Video Export span the portrait iPhone width.

## Acceptance

- One visible undo and redo in the normal editor, portrait and landscape; tab row slots at least 44 pt at 375 pt; no truncated Auto Caption tab; Bold toggle inside the panel; iPad layout code path unchanged.

## Evidence

- iPhone 17 Pro simulator `after.xcresult`: 195 of 195 passed, including `PhoneSurfaceScreenshotUITests`, `StylePresetsUITests`, `PhoneTabBarCatalogTests`, `ProjectMenuPopupPlacementTests`. Screens in `before/` and `after/`.
- `build_localization.py check` passed. `inventory_app_brand.py --check` exited 1 with `user_visible_total: 27`; its output names no PhoneSurface or PHNCHR path, and no baseline comparison was made.
- iPad 11 simulator: `StylePresetsUITests`, `ProjectMenuPopupPlacementTests` and `TaptionStudioSoftVisualSystemTests` passed (`ipad.xcresult`); `ThemePolishScreenshotUITests` default theme failed in that batch and passed alone (`ipad2.xcresult`, `ipad/`).
- `BatchCaptionQueueUITests` on iPad: 17 failed, mostly at setup with "Owned QUE261 queue required" or a missing Downloads folder. No verdict on the iPad Open Files menu, and no baseline run was made to confirm they fail without this change.

- Temporary iPhone 11 Pro simulator (375 pt, deleted afterwards) `w375final.xcresult`: 30 of 30 passed on the final source, including both `PhoneSurfaceScreenshotUITests`, `PhoneTabBarCatalogTests`, `PhoneTransportPillLayoutTests`, `ProjectMenuPopupPlacementTests`. Screens in `w375/`.
- iPhone 17 Pro simulator `landscape.xcresult`: 26 of 26 passed before the Bold inset, in landscape and portrait. Screen in `landscape/`.
- iPhone 18 Pro Max, `devicectl` install, launch and screen capture in landscape, Korean: `iphone18/editor-launch.png` (first pass, no undo or redo) and `iphone18/editor-fixed.png` (both in the tab row, ten even slots). The black panel at the right edge of those captures is the system Dynamic Island showing another app's activity, judged from its cat icon and its position; it is not app chrome.

- iPhone 17 Pro simulator `commit.xcresult`: 50 of 50 passed on the committed source, including `A11yDSubtitleEditorTests/styleSurfacesHideScrimsAndOfferModalActions()`, `StylePresetsUITests` and both `PhoneSurfaceScreenshotUITests`.

- iPad Pro 12.9 (physical), `devicectl` install, launch and capture, Korean, landscape: `ipadpro/editor.png`. One undo and redo in the key column, none in the bottom menu.
- iPad 11 simulator `ipadsim.xcresult`: `PhoneSurfaceScreenshotUITests/testPadMenusKeepTheirLayout()` passed. Open Files, Project and Video Export keep the 300 pt card (`ipadpro/ipad-*.png`).
- `StylePresetsUITests/testSaveApplyAndDeleteAStylePresetOnAnOpenProject()` on the iPad simulator failed in that batch at line 77 (no `"changed":true` apply event in the automation log) and passed alone (`ipadsim2.xcresult`). Cause not found; the log from the failing run was overwritten by the rerun.

## Follow-up on the open captures (uncommitted source)

- Korean: `화면` on the top chip truncated to an ellipsis (`final/` before the fix, not kept); the label now has a fixed width and reads in full (`final/ko-editor.png`). The cause of the narrow width was not found. The Auto Caption and Style tabs fit in Korean.
- Unsaved state painted More red, although Save has its own icon in the tab row. The Save icon now turns red and More stays neutral when `onSave` exists (`final/iphone-hanji-warm-light-editor.png`).
- Light theme: editor, Auto Caption, Style and More read correctly (`final/`).
- `final.xcresult` on this source: 34 tests, 32 passed, 1 skipped (`testPadMenusKeepTheirLayout`, iPad only), 1 failed: `ThemePolishScreenshotUITests` light theme timed out on `start-ch2` in the batch, and passed alone (`final-light.xcresult`). The same batch pattern as the iPad runs; cause not found.
- `check_release_stack.sh`: passed at 896 KB on this source, on the simulator with its stack lowered. Not a device run.

## Keyboard covered the transport pill (fixed on the simulator)

- Cause: with the on-screen keyboard up, the bar stays at the screen bottom behind the keyboard, and the pill's lift is measured from the bar. The keyboard lock also required `editingTimelineSubtitleID`, while the iPhone pencil edits with `editingSubtitleEditorID`, so the lock was off and the pill showed no undo. Whether this predates this work is not established: `71c0539f7` did not change the lift, and no baseline build was run.
- Solution: on iPhone the lock also covers `editingSubtitleEditorID`, and `PhoneTransportPillPlacement.keyboardEdgeLift` rests the pill 6 pt above the keyboard's top edge. iPad keeps its condition and lane.
- Evidence, iPhone 17 Pro simulator, Korean, on-screen keyboard, forced software contract: `final/keyboard-pill-fixed.png` (pill above the keyboard, six buttons with undo); `final/keyboard-pill-undo.png` (tapping the pill's undo applied, the keyboard stayed, the pill followed a shorter keyboard). Driven by hand, not by a kept test.
- `final.xcresult` on this source: 154 tests, 153 passed, 1 skipped (iPad only). Named: `PhoneSurfaceScreenshotUITests`, `StylePresetsUITests`, `PhoneTabBarCatalogTests`, `PhoneTransportPillLayoutTests`, `ProjectMenuPopupPlacementTests`, `BottomMenuPresentationTests`, `SubtitleSoftwareKeyboardToolbarTests`, `KeyboardNavigationOverlayPolicyTests`. This run does not exercise the keyboard pill.
- Limits: no physical device; phone landscape with the keyboard not captured; the pill sits over part of the zoom strip and the subtitle lane while typing. The Release stack gate passed before this fix and was not rerun, because a clean gate build needs about 8 GB and the disk has about 7 GB free.
- Not investigated: after a fresh launch the first pencil tap raises the keyboard, then about 0.9 s later the keyboard hides and editing ends (`did_show` then `did_hide`). A second tap stays up. Seen on every fresh launch on the simulator, including under XCUITest, which is why no keyboard test was kept. Not known whether a device does this.

## Preset announcement

- Cause: `91451f7db` (FEAT-014) moved preset errors into `StylePresetLibraryCoordinator` and dropped the VoiceOver announcement of the save failure line, so 364 and 365 ship without it.
- Solution: the overlay announces the message line whenever `presetCoordinator.message` changes. This covers save, library, export and import messages, not only the save failure.
- Limit: the check is a source assertion. VoiceOver speech was not heard. Two identical failures in a row announce once, because the message value does not change between them.

## Not proved

- `iphone18.xcresult` and `ipadpro.xcresult`: XCUITests could not run on iPhone 18 or iPad Pro ("Timed out while enabling automation mode"). Settings > Developer > Enable UI Automation is the likely cause, not confirmed. The iPad Pro saw the editor only: no taps and no popups. So no taps, popups or More sheet were observed on a physical device, and no portrait capture (the phone sits in landscape). iPhone 11 Pro not touched by owner instruction.
- The build on iPhone 18 predates the Bold inset. The inset was checked on the simulator only.
- The 195-test run predates the landscape fix and the Bold inset; only the focused set above was rerun on the final source. The Release stack gate passed later on the simulator, before the keyboard fix (see the follow-up).
- Korean and the light theme were seen on the simulator only.

## Found, not changed

- Chapter List stays a tall card with empty space when it has no chapters.

## Code review of `ea7f9a975..8d0ac513a` (not fixed)

Found by reading the code and its callers, not reproduced:

- The keyboard pill lift runs before the portrait check, so it also applies in iPhone landscape with the keyboard up.
- Video Export uses the compact size class and Open Files uses width < 520, so Export spans the whole landscape width on non-Max iPhones.
- The Canvas chip's fixed width can push into neighboring controls with longer text.
- A scrolling Auto Caption tab row may open with the selected tab out of view.
- A repeated identical preset message is not announced again.
- The keyboard lock special-cases the iPhone pencil edit ID; other text fields can still hide the pill.
- The 520 pt threshold appears in two places.
- The new unit test covers only the lift arithmetic, not the lock condition or the pill's undo.
- `ViewThatFits` in the segmented control measures two rows and deepens the view body.

## Candidate 00.03.60 (366)

- Cut on the reviewed source with the findings above open (`ed5ee44d0`).
- Delivered: Release stack gate passed at 896 KB, IPA readback 00.03.60 (366), `UPLOAD SUCCEEDED`, `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID` (`ios/Reports/TestFlight/00.03.60-366.json`). The first pipeline run stopped before archiving because the gate found no simulator on its own; the rerun named one. Internal group visibility and a TestFlight install were not checked.

## Review fixes after 366 (uncommitted)

- Keyboard pill lift: `PhoneTransportPillPlacement.usesKeyboardEdgeLift` now requires `isActive` (phone, not landscape). iPhone landscape with the keyboard up goes back to the 365 lane placement; that placement was not observed in this run.
- Keyboard lock: the condition moved to `PhoneTransportPillPlacement.locksToKeyboardEdge` with the same meaning, so it can be unit-tested.
- Video Export card: width now comes from `ProjectMenuPopupPlacement.cardWidth(containerWidth:)`, the Open Files rule (full width under 520 pt, 300 pt otherwise). The size-class branch is gone, so the 520 pt rule lives in one function.
- Tests added in `PhoneTransportPillLayoutTests`: `keyboardLockCountsThePhonePencilEditOnly()`, `keyboardEdgeLiftIsPhonePortraitOnly()`, `keyboardLockedPillKeepsUndoAndWiresIt()` (button count plus source wiring), `exportCardSharesTheOpenFilesWidthRule()`.
- Evidence: STK-iPhone17Pro simulator `review.xcresult`, 47 of 47 passed, all five keyboard/export selectors listed in it. Suites: `PhoneTransportPillLayoutTests`, `ProjectMenuPopupPlacementTests`, `PhoneTabBarCatalogTests`, `SubtitleStyleFooterButtonContractTests`, `HelpScreenshotForceStateTests`. No screen capture, no device, no Release stack gate on this source.
- Left open, not reproduced: Canvas chip fixed width, scrolling tab row opening off the selection, repeated preset message not re-announced, other text fields not locking the pill, `ViewThatFits` body depth.

## First pencil tap after a fresh launch (item 2, not reproduced)

- Route: `PhoneSurfaceScreenshotUITests/testFirstPencilTapKeepsTheKeyboard()` (new, kept as a regression guard at the owner's request, uncommitted). Launches the `start-ch2` editor, taps `button.video.editSubtitle`, and checks the keyboard about every 0.25 s for 3 s.
- STK-iPhone17Pro simulator, today's source: `kbd/repro.xcresult` 1 of 1 passed, `kbd/repeat.xcresult` 4 of 4 passed (`-test-iterations 4 -run-tests-until-failure`). The keyboard was up in every check. Screen: `kbd/first-pencil-tap.png` (keyboard up, pill with undo above it).
- `kbd/input.jsonl`: right after the pencil tap the system posts a show, then a hide cycle (`did_hide_collapse_deferred_for_live_session`). The 1 s collapse settle holds it and is cancelled by the next `did_show`. `collapse_settle_applied` never appears, and `keyboard_retention preserved_locked_editing` follows. Entering edit took 3.5 s (`action_invoked` → `entry_result`).
- Open: the earlier observation's route and source were not recorded, so a difference in route is not ruled out. No baseline on `773688398` was run, because today's change touches only the landscape lift and portrait goes through the same path. No device run.
