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
