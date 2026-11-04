# HLPPOP1104 — Help styled like the app's popups

## Cause

Help was a system sheet with its own header, fill, tabs and rows, unlike the editor's popups.

## Solution

- `ContentView`: Help opens as an overlay instead of a `.sheet`.
- `HelpScreenView`: scrim plus card through `taptionMainScreenPopupChrome`, standard popup width, popup title row with icon and X, subtitle removed. `HelpCardHeightLimit` caps the height at 640 pt without filling it.
- `HelpFocusedView`: tabs use `CompactPopupSegmentedControl`, actions and legal rows use `TaptionPopupCommandRow`. Accessibility identifiers kept.
- `HelpLegalDocumentViews`: documents sit on the card surface.

## Acceptance

Help reads as the same popup family on iPad and iPhone; all Help routes still open and close.

## Evidence

Simulator, uncommitted source:
- `HelpPracticeUITests/testHelpIsAPopupWithItsLegalDocuments`: passed on iPad 11 and iPhone 18 Pro, Debug. Screenshots viewed: iPad home; iPhone chapters and licenses.
- `HelpContentTests`, `HelpTourCatalogTests`, `HelpFirstStartTests`: 50 of 50, on the build before the height-limit change.
- `check_release_stack.sh`: passed at 896 KB on the iPhone simulator.

## Not proved

- Device and hand check, light theme, VoiceOver, landscape iPhone, hardware key shortcuts while Help is open. A sheet blocked the editor beneath for VoiceOver and key input; the overlay may not.
- Left as is: the 단축키 button above the tabs duplicates the 단축키 tab. Chapter rows keep their own fill and border, which differ from command rows.
- Not committed, not cut, not uploaded.

## iPad install (2026-11-04)

- Debug build of the uncommitted Help change, iPad Pro 12.9 (6th gen) `00008112-000964980E45401E`: build succeeded, dylib contains `button.help.close`.
- Readback: `com.taption.studio` 00.03.55 (361), new install URL. Launched; process 5836 alive 8 s later.
- Not proved: Help opened on the device. Owner observation pending. Debug signing, not the Release configuration.

## Settings-size five tabs (owner 2026-11-04)

- Change: Help uses `PopupViewportPolicy.primaryEditorLayout`, the Settings segmented tabs and footer button. Tabs: Get Started, Touch Widget, Shortcuts, Privacy Policy, Open Source Notices. Footer: one Close (owner choice). The keyboard reference is embedded in its tab; its own popup is gone.
- Simulator: `tabs-ipad.xcresult` 33/33 (`testHelpIsAPopupWithItsLegalDocuments`, `HelpScreenViewTests`, `KeyboardShortcutCatalogTests`); `tabs-iphone.xcresult` 1/1. Touch Widget fits without scrolling on iPad 11 and iPhone 18 Pro with no progress recorded (screenshots); not observed with Resume and Start over showing.
- iPad device: Debug build installed and launched, process alive. Owner observation pending. Release stack gate not rerun on this change; `build_testflight.sh` runs it before upload.

## TestFlight 00.03.56 (362)

- Commit `549814242`; `de005e2b8` before it only renamed the release note after a failed `git add`, pushed, fixed forward.
- First run stopped at the stack gate: no simulator name starts with iPhone. Rerun with `TAPTION_STACK_GATE_SIMULATOR`: gate passed at 896 KB, IPA readback matches, Apple accepted, `BUILD=VALID`, `IMPORT=VALID` (`ios/Reports/TestFlight/00.03.56-362.json`).
- Not proved: Internal group visibility, device install, launch and behavior. The changes below are not in 362.

## Tour starts from the example project (owner 2026-11-04, uncommitted)

- Change: tour starts on Home with the example row and Open Project; the second step's button opens the example through `openRecentProject`; `HelpExampleProjectLocation` keeps a lasting copy in recent projects. The eight special button and zoom steps place the card left of the target, so the arrow enters at left centre. Generate highlights the auto caption button.
- Found by step screenshots and fixed: leaving Home rebuilt the overlay and restarted the tour (index now in `ContentView`); Home anchors never reached the overlay; iPhone auto caption had no anchor; Skip wrapped in narrow cards; opening the example renamed its recent row.
- Simulator: `tour3-sim.xcresult` 78/78 on iPad 11, including `testTheTourOpensTheExampleProjectFirst`. `tour2-iphone.xcresult` 1/1 on iPhone 17 Pro before the last rename fix. Steps 1, 2, 3, 5, 9, 18 viewed on both.
- iPad device: not run. `devicectl` reports the iPad `unavailable` and `build-for-testing` could not find it. Release stack gate not rerun.

## iPhone 11 Pro XCTest (owner 2026-11-04)

- `iphone11-help.xcresult`: build for device succeeded, no test ran. Runner: "Timed out while enabling automation mode" after 75 s. No verdict on any of the four selectors.
- Rerun with a relaunch check: `tour4-ipad.xcresult` 78/78 on iPad 11; `tour4-iphone.xcresult` 1/1 on iPhone 17 Pro. The test finishes the tour, relaunches and finds "예시 프로젝트" in the recent projects panel by accessibility label; the relaunch screenshot shows the splash, so the name is not visually observed.
- `check_release_stack.sh`: passed at 896 KB on STK-iPhone17Pro, on this source. `build_localization.py check`: passes.
- iPhone 11 Pro: owner said to leave it alone; no device run. Device behavior of the tour is not proved.

## TestFlight 00.03.57 (363)

- Commits `7c5453e18`, `438c664c6`, not pushed. Stack gate passed at 896 KB, IPA readback matches, Apple accepted, `BUILD=VALID`, `IMPORT=VALID`, delivery `8417e39b-e10f-48c1-91df-3b547245154a` (`ios/Reports/TestFlight/00.03.57-363.json`).
- Not proved: Internal group visibility, device install, launch and behavior.
