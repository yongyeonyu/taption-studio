# HLPLND1103 — Help tutorial, first start, small features, refactor, TestFlight

## Cause

- Tour arrow (`HelpCoreTutorialOverlay.swift`): head angle follows the chord, not the curve tangent;
  the dash pattern covers the head, so the tip falls in a gap; the tip lands on the real control.
- Tour and tutorial use different spotlight geometry; step definitions are spread across switches.
- Five steps passed on the wrong action; `zoomWindow` was declared in both the tour and the tutorial, so the tutorial step resolved to the tell step. Sample media had no recent-project or autosave guard.

## Benchmark (lane R, 2026-11-03)

Verified from vendor documents or cited teardowns:

| Source | Finding | URL |
|---|---|---|
| Apple HIG Onboarding | Teach through interactivity; brief; skippable and findable later; no licensing in the flow | https://developer.apple.com/design/human-interface-guidelines/onboarding |
| Apple HIG Offering help | Nonstandard input needs animation or graphics; 1-2 sentences | https://developer.apple.com/design/human-interface-guidelines/offering-help |
| TipKit | Tips as data with rules; ordered groups; invalidate on the performed action | https://developer.apple.com/documentation/tipkit |
| NN/g | Tutorial readers rated tasks harder in a 70-user study; visible Skip, one concept per card | https://www.nngroup.com/articles/mobile-tutorials/ |
| Final Cut Pro iPad | No first-open walkthrough documented; opt-in demo project | https://support.apple.com/guide/final-cut-pro-ipad/deve71a8fd41/ipados |
| Linear | Checklist and replay through the command menu | https://linear.app/changelog/2019-05-09-first-time-user-experience |
| Driver.js (MIT) | Steps as data; side flips when it does not fit; progress text | https://driverjs.com/docs/configuration |
| Shepherd.js (AGPL) | `advanceOn` a real event; cutout padding and radius. Pattern only | https://docs.shepherdjs.dev/guides/usage/ |
| Floating UI | Arrow side derives from the final placement; clamp with padding | https://floating-ui.com/docs/arrow |
| ephread/Instructions (MIT) | Cutout path, arrow orientation, point of interest | https://github.com/ephread/Instructions |

Not verified: first-run tutorials of CapCut, DaVinci Resolve iPad and LumaFusion; Mobbin and Page Flows
pages were not reachable. No claim is made about those apps.

Design rules taken: advance on the real action only; steps as data; one action per step; animate
multi-finger gestures; visible Skip and a replay path in Help; `n of 6` progress; wrong action keeps
the card and re-emphasizes the target; choose the card side, flip if clipped; dim with a cutout that
stays touchable; bundled sample with no download gate; Help home as a checklist with restart.

## Evidence

- Phase 0 focused unit tests, iPad simulator: 30 of 30 passed (`phase0-help.xcresult`).
- Automation session on the owner iPad over the local network: probe XCUITest passed 2026-11-03 01:17.
- Owner iPad 12.9 (6th gen), local network, source 145855c7c, `ipad-help-practice.xcresult`: step 2 did not advance within 5 s
  (`HelpPracticeUITests.testAStepPassesOnlyForTheAskedGesture()`, 1 test, 0 passed). Automation setup took 65 s; no passcode prompt.
  Product failure reproduced on the device; lane G holds the fix candidates.

## Owner changes during the run

- 2026-11-03: the lasso is not implemented. The restored touch control, its two tutorial steps, the
  Selection chapter and their copy were removed. The keyboard shortcut path was left unchanged.

## Evidence after the lasso removal

- Focused Help unit tests, iPad simulator: 66 of 66 passed in 6 suites (`lane-help.xcresult`). Not yet run on a device.

## Contact addresses (owner 2026-11-03)

- Privacy contact `hello@bokkiyaw.com`, bug report Bcc `support@bokkiyaw.com`. `HelpContentTests`, `HelpGuideManifestTests`,
  `BugReportShareTests`: 55 of 55 passed on the iPad simulator (`lane-contact.xcresult`). Mailbox delivery is not verified.
- iPad XCUITest rerun on the fix: runner timed out enabling automation mode (`ipad-help-practice2.xcresult`). No test ran; no verdict on step 2.

## Step 2 cause and fix

- A long press toggles precise search and the mode outlasts the drag. Reproduced on the simulator (`sim-help-ui.xcresult`, failed at
  step 2). `HelpTourStep.startsInNormalSearchMode` resets the mode at the step's start: the same test passes (`sim-help-ui2.xcresult`, 26 of 26).
  Device rerun not done.

## Scope of candidate 00.03.54 (360)

- In: Help phase and owner changes. Not started on owner direction to upload first: FEAT-001, 009, 012, 014, 017, 022 and the refactor waves.

## TestFlight

- 00.03.54 (360) from `1c8688156`: IPA readback matches, Apple accepted the upload, `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`,
  delivery `8ae48e09-6a01-4c91-a2e6-7de2035950d2` (`ios/Reports/TestFlight/00.03.54-360.json`).
- Not proved: Internal group build and tester visibility, device install, launch and behavior.
