# iPhone lanes — 01.01.61 (193)

Date: 2026-07-12  
Device: iPhone 14 Pro, iOS 26.5  
Installed app: `01.01.61 (193)`

## Scope

Validate the queued phone File menu, cursor-left/keyboard behavior, and
landscape popup budgets on a physical iPhone. This proof does not enable the
public iPhone Release target, which remains owner-gated.

## Policy tests

- `PopupViewportPolicyTests`: `3/3` PASS.
- `EditorWidgetLayoutTests`: `40/40` PASS.
- `KeyboardNavigationOverlayPolicyTests`: `52/52` PASS.

The first combined invocation ended before assertions because the test runner
exited with code 0 during bootstrap. Each suite then passed independently; the
bootstrap event is not counted as a product failure.

## Physical UI tests

- portrait File menu and editor identifiers: `1/1` PASS.
- portrait subtitle editor previous/next/cursor-left/cursor-right keyboard
  retention: `1/1` PASS.
- landscape Settings and Subtitle Style viewport budgets: `1/1` PASS.

Visual inspection confirmed:

- the portrait File menu remains inside the screen and exposes `File`;
- cursor controls remain visible above the software keyboard;
- landscape Settings and Subtitle Style panels, tabs and footer actions remain
  inside the viewport without clipping.

## Evidence paths

- `ios/Reports/TestResults/iphone-popup-policy-193.xcresult`
- `ios/Reports/TestResults/iphone-layout-policy-193.xcresult`
- `ios/Reports/TestResults/iphone-keyboard-policy-193.xcresult`
- `ios/Reports/TestResults/iphone-file-menu-193.xcresult`
- `ios/Reports/TestResults/iphone-cursor-keyboard-193.xcresult`
- `ios/Reports/TestResults/iphone-landscape-popups-193.xcresult`
- `ios/Reports/BetaDeviceTest/iphone-lanes-193/`

## Release boundary

The functional phone bugs in the live engineering queue are closed on the
iPhone 14 Pro. Public iPhone enablement remains blocked on owner approval and a
connected low-end iPhone memory/Recognition/playback/thermal/touch matrix.
`CADisableMinimumFrameDurationOnPhone` remains deferred to that batch.
