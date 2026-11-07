# HLPTUT1106 — Help tutorial flow, step checks, privacy text, Help version, AI tab

Owner requests on 2026-11-06, all uncommitted.

## Requests

1. The touch widget tutorial card sat too high; move it to the centre.
2. After the basic tour in "Get started", go on to the touch widget tutorial.
3. Step 4 of 5 (Navigation): `<<`/`>>` never showed "Well done".
4. When a touch widget chapter (7 of them) ends, ask whether to go to the next one and continue.
5. Check every touch widget step's copy against what really passes it, and fix.
6. Privacy policy: seller = BOKKIYAW, no personal data; contact email = support@bokkiyaw.com.
7. Help guide: version and build in the bottom-left corner.
8. Settings: the AI tab shows only "Coming soon" (준비 중입니다.); keep the existing AI code.
9. Keyboard shortcuts: choose an Apple or Windows keyboard so keys read differently, draw a themed keyboard with the step's keys highlighted, and run the shortcuts as a step-by-step tutorial like the touch widget.

## Causes and changes

- **Step 4 (`skipBoundary`).** The special `<<`/`>>` call `selectAdjacentSubtitleSegment`. It selects the previous or next subtitle and parks the playhead in its middle (`ContentViewModel+VoiceInput.swift`). The check required the playhead on a subtitle edge, so it could never pass. The copy said "jump to a subtitle boundary", and the preview showed the transport skip row. Seen on the iPad simulator: `script_next` logged, the playhead moved to frame 7, no boundary event. Change: the ledger counts `recordSubtitleStep()` in both adjacent-subtitle paths, the step passes on `subtitleStepped`, the copy reads "Move to the previous or next subtitle." / "이전 또는 다음 자막으로 이동해 보세요.", and the preview is removed. A first attempt hooked `jumpToPrevious/NextBoundary` (the transport), which this button does not call. It was reverted after the iPad run showed it.
- **Card position.** `HelpPracticeCardPlacement` centres the card. When the centred card would cover the spotlight, it rests just above the target, then just below, and only then in the old top band. The connector side follows.
- **Tour → practice.** The tour's last card now has "Practice the touch widget" (터치 위젯 연습하기) as its primary button, with Done beside it. The button ends the tour and opens the first chapter this device can do.
- **Chapter hand-off.** A finished chapter, and the first run, show "You finished this practice. Next up: {next}. Keep going?" with Finish and Continue. Continue loads the next chapter without leaving the sample (`HelpTourCatalog.chapter(after:in:)`, which skips chapters with no available step). The last chapter keeps the old finish text.
- **Step audit** (subagent read of every step, then spot-checked in code):
  - Subtitle splits (two-finger slice, handle, scissors on the subtitle target) open the split box and change the count only after OK. Copy for `sliceSubtitle`, `handleSlice` and `scissorsCut` now says to tap OK.
  - The handle's subtitle split recorded no edit source. It now records `playhead_slice_handle`, as its clip split already did.
  - `marker`: the button opens a menu. Copy now says to choose "Add Marker & Memo".
  - `clipTransition`: selecting a clip clears the seam. Copy now says to tap the handle between two clips, then the transition button, then Apply.
  - `alignBoundary` and `alignTiming`: after earlier steps the playhead often sits on an edge already. Copy now says to move off the edge first.
  - `timelineSelect`: copy says to pick a block that is not selected. `timelineTrim`: copy says to zoom in with 8s first.
- **Privacy policy.** "Controller / seller: BOKKIYAW." in English and Korean. The four policy sections give support@bokkiyaw.com. Also changed: the Swift fallback (`HelpContent.swift`), the test (now also asserts the old name is absent) and `ACTION_ITEMS.md`.
- **Help version.** `HelpContent.buildLabel` ("v00.03.60 (366)") sits on the footer's left (`label.help.footer_version`).
- **AI tab.** `.ai` shows `aiComingSoonContent` ("Coming soon." / "준비 중입니다."). `aiCategoryContent` and its views are unchanged.

## Evidence

- STK-iPhone17Pro simulator, unit tests: `unit.xcresult` 104/104 (before the audit fixes), then `unit3.xcresult` 94/94 on the final source. Suites: `HelpTourCatalogTests`, `HelpPracticeTutorialTests`, `HelpContentTests`, `HelpConnectorGeometryTests`, `HelpLanguageTests`, `AISettingsContractTests`, `SubtitleLearningEntryPointTests`, `MenuStyleConsistencyTests`. New: `chaptersHandOnInHelpOrder()`, `skipBoundaryPassesOnASubtitleStep()`, `practiceCardCentresUnlessItWouldCoverTheTarget()`. The `HelpFocusedCatalogTests` selector matched no suite; no such suite exists.
- IPD-iPad11 simulator, portrait: `ipad-ui3.xcresult`, `testBoundaryJumpPassesAndAChapterHandsOn()` passed. Captures in `ipad3/`:
  - `help-footer-version`: the footer reads v00.03.60 (366).
  - `navigation-step-4-card`: the card rests above the special buttons.
  - `navigation-step-5-after-jump`: `>>` passed step 4.
  - `navigation-finished-ask-next` and `zoom-step-1-card`: see `pair.png`.
  - In `ipad-ui2`, the card showed "Well done" about 3 s after the tap and advanced at about 7 s (`ipad2/rec-104.png`). The test's wait went from 6 s to 15 s.
- `ipad-ui2.xcresult`: `testAStepPassesOnlyForTheAskedGesture()` failed at step 2. The drag resolved `pan` instead of `precise_scrub` (app log), because XCUITest held the touch too briefly. The same test passed in `ipad-ui.xcresult` on an earlier source. Not rerun.
- `build_localization.py check` passed after each copy change.

## Not proved

- No physical device. iPhone not captured for the card position or the hand-off. iPad landscape (the owner's screenshot) not captured.
- The AI tab and the tour's new last button were not seen on screen. UI tests that open the AI tab's old content (`SettingsLearningPopupGeometryUITests`) were not run and will fail by design.
- The audit fixes are copy and source changes. None of the steps were run end to end except navigation 1–5.

## Open

- `expression` cannot pass on the sample: its SRT has no speakers, and the face button needs a speaker with an avatar. Needs an owner decision.
- Audit risks not changed: eraser and scissors targets carry over from saved settings; on compact iPhone, the eraser and I buttons are hidden until tools are expanded; `clipReorder` and `keyboardScrub` were not traced.
- `HelpGuideTokens.supportEmail` (the `{supportEmail}` token in Help copy) is still hello@bokkiyaw.com. The App Store support/privacy URLs still point to `yongyeonyu.github.io`, and the hosted page may still show the old seller and email.

## Shortcut tutorial (request 9)

- **Keyboard choice.** The Help Shortcuts tab has an Apple keyboard / Windows keyboard selector (`help.shortcuts.keyboardLayout`, per device). Windows names ⌘ ⌥ ⌃ ⇧ ⌫ ⌦ as Win, Alt, Ctrl, Shift, Backspace, Delete; iPadOS maps a PC keyboard's Windows key to Command and Alt to Option. Every key cap in the list follows it (`HelpKeyboardLayout.display`). Display only: chords and routing do not change.
- **Practice.** "Practice shortcuts" in the same tab opens seven steps over the sample (`HelpTourCatalog.shortcutPractice`, chapter `.shortcuts`): Space play/pause, → next frame, ↓ subtitle end, ⌥→ push end (needs a selected subtitle), ⌘B split clip, ⌘Z undo, M marker. A step passes only when the editor ran that shortcut. The ledger records the remappable action ID at each keyboard path: `applyShortcutRouteResult`, the space and undo key commands, `performNLEClipKeyboardCommand`, and `performRemappableKeyboardShortcut` for remapped keys. The card names the reader's own chord, overrides included. Without a hardware keyboard, the card says to connect one or skip.
- **Keyboard picture.** `HelpShortcutKeyboardView` draws five rows in the editor palette (`subtleControlFill`, `border`; lit keys use `accentPrimaryStrongFill`). The bottom row follows the layout. The chord's keys light up, both sides for modifiers. It is hidden from VoiceOver, because the text names the keys.
- **Evidence.**
  - `unit5.xcresult`: 112/112, including `HelpShortcutPracticeTests` (7). That suite first caught arrow keys not lighting, because `rightArrow` was lowercased; fixed.
  - IPD-iPad11, `ipad-ui4.xcresult`: `testShortcutPracticePassesOnTheAskedKey()` passed. It chose Windows then Apple in the tab, started the practice, and a typed Space passed step 1; a wrong key (M) did not pass step 2. Captures in `ipad4/` (`pair.png`: Windows tab and step 1 with Space lit).
  - After that run the Return key label changed from "↩" (drawn as an emoji) to "return" / "Enter"; `unit6.xcresult` 112/112 on that source.
- **Not proved.**
  - Steps 3–7 were not typed through end to end.
  - No physical keyboard and no device.
  - The tab's introduction sentence still explains the Apple symbols in both modes.
  - Shortcut progress is not saved between sessions, because `HelpTourProgressStore` only stores touch widget steps.

## Owner decisions (2026-11-07)

1. `expression`: seed the sample with two speakers and default avatars so the step can pass.
2. Shortcuts tab intro: follow the chosen layout (Windows names Win/Alt).
3. Shortcut practice progress is saved like the touch widget steps.
4. Every in-app support address becomes support@bokkiyaw.com (`HelpGuideTokens.supportEmail`).
5. Support/privacy URLs move to bokkiyaw.com. Code and page text are prepared here; hosting and App Store Connect are the owner's.
6. After the last touch widget chapter, offer the shortcut practice only when a hardware keyboard is connected.
7. Split the shortcut practice into two chapters, playback/navigation and editing, with the same hand-off question.
8. iPhone shows the shortcut practice only with a hardware keyboard connected.
9. Settings AI tab: dimmed, and still shows "Coming soon" when chosen.
10. `SettingsLearningPopupGeometryUITests`: assert the AI tab shows only "Coming soon".
11. Eraser/scissors target: a step sets the target it needs and the owner's setting returns when practice ends.
12. After 1–11 are in and tested, commit per request (no push).

## Decisions 1–11 applied (2026-11-07)

- **1 Expression.** `HelpPracticeSampleSpeakers` alternates the practice sample's real rows between speakers `00`/`01` and gives slot 0 the Tapti avatar and slot 1 the owner cat (both built-in, with expressions). `openHelpPracticeSample` assigns them directly after the import (no undo entry, no edit count), analyzes avatar performances and re-baselines the unsaved state. `endHelpPractice` puts the reader's own subtitle style back, so neither the sample's avatars nor a chosen expression reach the next project.
- **2 Intro.** `shortcuts.guide.introduction.windows`: "On a Windows keyboard, the Windows key works as Command and Alt works as Option." The Shortcuts tab picks it when Windows is chosen.
- **3 Progress.** `HelpTourProgressStore` now keeps `HelpTourCatalog.handsOn` (touch widget + shortcuts). Shortcut steps are saved on pass, the Shortcuts tab row reads "Practice shortcuts · 3/7" and opens the first unfinished shortcut chapter. The touch widget's Start over forgets only touch widget steps.
- **4 Email.** `HelpGuideTokens.supportEmail` = support@bokkiyaw.com; no hello@ is left in app copy.
- **5 URLs.** `AppStoreSubmissionMetadata`: marketing/support `https://bokkiyaw.com/finalier/`, privacy `https://bokkiyaw.com/finalier/privacy/` (paths chosen here; tests and the packet script test follow). Draft pages generated from the in-app policy: `web/index.html`, `web/privacy/index.html` (no personal name). Hosting and App Store Connect remain the owner's (`ACTION_ITEMS.md`).
- **6/7 Chapters.** Shortcuts are two chapters, `shortcutPlayback` (Space, →, ↓) and `shortcutEditing` (⌥→, ⌘B, ⌘Z, M), with the same "Next up … Keep going?" hand-off. After the touch widget's last chapter the hand-off offers the shortcuts only with a hardware keyboard (`HelpTourCatalog.handOnSteps`).
- **8 iPhone.** The practice row shows on iPad always and on iPhone only with a hardware keyboard; it follows keyboard connect/disconnect.
- **9 AI tab.** `CompactPopupSegmentedControl.isDimmed` draws the AI tab at the disabled opacity while it stays selectable and shows "Coming soon".
- **10 Test.** `SettingsLearningPopupGeometryUITests` now asserts the AI tab shows `label.settings.ai.coming_soon` and none of the old tabs.
- **11 Tool targets.** Opening the practice sets the scissors and eraser targets to the factory clip target; the existing settings snapshot restores the reader's targets at the end. If the app is killed mid-practice, the factory targets stay.

### Evidence

- STK-iPhone17Pro, `unit8.xcresult`: 140 tests in 12 suites passed, including the five new tests (`theShortcutPracticeIsTwoChaptersThatHandOn()`, `theTouchWidgetHandsOnToShortcutsOnlyWithAKeyboard()`, `shortcutProgressIsSavedAndResumes()`, `iPhoneOffersThePracticeOnlyWithAKeyboard()`, `thePracticeSampleGivesTheFaceButtonASpeakerWithExpressions()`). `unit7` failed to compile only because the run started before the speaker code was added.
- `Scripts/test_write_app_store_text_submission_packet.py`: 7 tests OK. `build_localization.py check` passed.

## Side-session handoffs (2026-11-07, sessions archived)

- **SMPVID1106 sample video** — not committed, not pushed. New HelpSample EN/KO × 16:9/9:16 videos and code are in the working tree.
  - Unit tests: unit3 passed 49, skipped 1 (`ios/Reports/SMPVID1106/`).
  - Owner-approved commit paths: editor-ui.md, HelpStartStateCatalog, HelpTutorialSampleMedia, HelpSample/* (7 added, 3 deleted), ThirdParty notice index, HelpStartStateBuilder, HelpCoreTutorialCardLayoutTests, HelpStartStateTests, HelpTutorialSampleMediaTests, EditorAccessibilityIdentifierSeamSourceTests, BasicInteractionCoverageUITests.
  - Remaining: one device install bundled with FLOGO, then on device: the sample opens, 8 cuts found, 18 Auto Caption lines, 2 speakers, practice steps pass.
  - Dreamina commercial terms must be recorded before shipping.
  - Practice sample speakers could switch to `cueSpeakerIDs`.
  - Owner decisions:
    1. Re-capture the KO screenshots.
    2. Clean up the old intro project in Recents.
    3. Approve the commit.
    4. App Store preview sizes.
- **STORSH1106 store shots** — everything is in gitignored `ios/Reports/STORSH1106/`; no tracked files changed.
  - Shots: 64 raw and 64 composed shots for Duo outer/inner, iPhone 6.9", iPad 13", EN and KO, plus promo 1920×1080 and 1080×1350.
  - Simulator only.
  - KO sets show the English sample.
  - The Auto Caption tab shows internal strings, so scene 03 uses Voice.
  - Owner decisions:
    1. Composed or raw set.
    2. KO now or after the re-capture.
    3. Upload authorization (not given).
- **FLOGO11061 app icon / splash**: commits 3fc81f95d and b464693f3 on main; not pushed.
  - Splash logo is 50% smaller. The dot sits inside the green bar on both the icon and the splash.
  - Build and install on iPhone 18 Pro Max and iPad Pro 12.9: done. Evidence is in `ios/Reports/FLOGO11061/`.
  - Not yet observed:
    - The r11 splash on iPad.
    - The dark and tinted home icons.
    - The reduced-motion path.
  - Not done:
    - The Icon Composer `.icon` file.
    - The `final-logo` SVG and `splash.html` still show the old dot position.
  - Owner decisions:
    - When to push.
    - Whether to make the `.icon` file.
    - How to check dark, tinted and reduced motion on a real device.
- **STORSH1106 KO re-capture**: done with the new KO sample (da87feb3b).
  - Replaced 32 raw KO captures and regenerated the KO appstore/ and promo images.
  - Final set: appstore/ composites, chosen by the owner.
  - The capture build is the HLPTUT UI-test sim build, because `build_simulator.sh` fails: it lacks `-skipMacroValidation` and the Xcode 27 flags.
  - Open items:
    - EN sets still use the old sample.
    - Upload is on hold.
    - Simulator STORSH-iPhone69 (6536C1B1…, about 3.4 GB) is left in place.
- **STORSH1106 EN re-capture**: done with the new EN sample. All 64 store shots (EN+KO) now use the new samples.
  - Review sheets: `review/compare-*.jpg` (8).
  - Simulator only.
  - Upload pending.
  - STORSH-iPhone69 simulator is kept.

## Every shortcut in the practice, full keyboard, clip key fix (2026-11-07)
- **Cause:**
  - The practice had 7 shortcut steps, and the drawn keyboard rows were uneven: no `\` or `'` key, flat arrows, empty space on the right.
  - Tracing every shortcut found two routing bugs:
    - ⌥[ / ⌥] ran the marker jump instead of the clip trim.
    - ⌘⌥← / ⌘⌥→ nudged the subtitle start instead of moving the clip.
  - Several keys never reported to the practice: a quick ↓ tap, Esc release, redo, merge, slice, the popup keys and the text-edit keys.
- **Solution:**
  - The practice now has 33 steps in 6 chapters: playback·moving, subtitle editing, markers, clips, split·merge, subtitle text. Every remappable action plus undo/redo/Tab/F2/Esc/⇧Return/⇧↑/Return is covered.
  - Full US keyboard: an esc/F-row, every row 15 units, inverted-T arrows, on both Apple and Windows.
  - The router sends ⌥[ ⌥] and ⌘⌥← → to the clip commands. Marker keys now fire only without modifiers.
  - The practice records every key path.
  - The kill-mid-practice settings recovery (`HelpPracticeSettingsRecovery`) restores settings on the next launch.
- **Evidence:**
  - unit12: 176 tests in 13 suites passed. Includes `everyKeyboardRowIsTheSameWidth()`, `fixedKeysReadOnTheChosenKeyboard()`, `theShortcutPracticeCoversEveryShortcutInSixChapters()`, `clipTrimAndMoveKeysRouteToTheClipNotMarkersOrBoundaries()` and `anUnfinishedPracticeKeepsTheReadersSettingsForRecovery()`.
  - ipad-ui17: `testEveryShortcutStepPassesEndToEnd` passed on the iPad simulator. 24 of 33 steps passed by real key presses.
- **Harness limit (not a pass):** XCUITest on the simulator never delivers ⌫, a lone Shift, Esc or Return to the app; its input log shows no such key. So 9 steps are skipped with a screenshot: delete, slice, slice-confirm, popup-confirm, merge-previous, popup-cancel, edit-text, soft-break, commit-text. They need a physical keyboard on a device.
- **Also found:** the simulator delivers XCUIKeyboardKey.F2 as HID F1, so the test sends F3.
