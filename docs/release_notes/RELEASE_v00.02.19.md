# Taption 00.02.19 (221)

- Release app version: `00.02.19`
- Document version: `00.02.19-ios`
- App build number: `221`
- Request: ship the removal of the Help tutorial media, which is the path behind a real
  device watchdog kill in 220. Supersedes `00.02.19`'s predecessor `00.02.18 (220)`.
- Candidate source: the 00.02.19/221 release-cut commit; archive and exported IPA provenance
  must be checked against its SHA.
- Shipping cut-analysis runtime remains sealed 1.3.4.
- Inherited from 220, unchanged: the transport row reorder (play → tab-timing "I" → pencil),
  visually confirmed by the owner on the iPad.

## Changes

- **The Help tutorial media is gone.** The 15 `help_tutorial_*` imagesets and
  `HelpTutorialClips.bundle` that shipped in 220 are removed (commit `02e48c3aa`). Tutorial pages
  render text-only, exactly as they did before the capture campaign.
  - Why: a real device crash report (`Taption-2026-09-18-091502.ips`) shows
    `HelpTutorialClipPlayer.makeUIView` building `AVPlayerItem(url:)` **synchronously on the main
    thread**, which blocks in a FigXPC round trip to the media asset daemon. The app was killed with
    `FRONTBOARD 0x8BADF00D` — "Failed to terminate gracefully after 5.0s". The clips only existed
    from 220 onwards, so this path did not exist in 219.
  - No code change was needed: `HelpTutorialMediaPolicy.clipURL(for:)` returns `nil` when the bundle
    is absent, and `HelpTutorialPageView.mediaSection` falls back to `EmptyView()` when both the
    screenshot and the clip are `nil`. Removing the assets closes the path outright.
  - Step 19 (`help-tutorial-19-trackpad-gestures`) was captured and shipped in 220 even though the
    scenario registry marks it `partialNeedsFollowUpSeam` and states "Not a placeholder: the step
    stays uncaptured" — with only the fixture preload it renders a static timeline rather than the
    touch widget mid-gesture. That misleading still is gone with this removal.

## Verification

- Help suites after the removal: **70 tests in 4 suites passed** (`HelpTutorialTests`,
  `HelpContentTests`, `HelpScreenViewTests`, `HelpScreenshotScenarioRegistryTests`).
- Wider pass on the media-free `main`: **303 tests in 13 suites passed**, including the suites that
  own the keyboard responder, trackpad and touch-widget area.
- The documented simulator baseline (8 issues / 5 suites in the full parallel lane) was re-measured
  focused: **58 tests in 5 suites passed** — those issues are load/timing artefacts of the full lane,
  not suite defects.
- Version checkpoint: `-only-testing:TaptionTests/TaptionTests`, `versionMatchesCurrentReleaseCheckpoint()`.
- Static version agreement: `Scripts/validate_version.sh`.

## Known issues carried into this candidate

- **The project-open stack-overflow crash is NOT fixed.** `EXC_BAD_ACCESS` / SIGSEGV, leaf
  `SubtitleSegmentsPanelView.touchWidgetArea`, first reported by the owner 2026-09-16 and still
  arriving on 219 and 220. The 2026-09-16 mitigation (`f1f4a9659`) defers the *acquisition* side by
  one main-queue turn; the 2026-09-18 log enters through
  `GlobalKeyboardShortcutResponder.resignFirstResponder()` instead, which is unguarded.
  - A fix was attempted and **reverted**: deferring the resign by one turn leaves a detached overlay
    as first responder, because `super.resignFirstResponder()` is a no-op once the view has left the
    window. `GlobalKeyboardShortcutResponderFocusAcquisitionTests.detachingFromWindowReleasesFirstResponder`
    pins the current synchronous contract and failed on the attempt. Resolving this needs an owner
    decision between changing that contract or reducing the depth of the timeline `body`.
  - It cannot be reproduced on the simulator: the main thread stack is 1 MB on device and 8 MB on the
    simulator, so any fix must be validated on hardware.
- The per-slide 12-frame real-UI captures are still missing (B11); only `help-touch-widget-slide-1`
  has a recording. Producing them needs a gesture-replay driver the app does not have.
- Tutorial step copy is still untranslated (`help_tutorial.json`: Korean 0 of 201).
- The pre-existing simulator failures in the full parallel lane are unchanged.

## Evidence status

- Physical-device install: not performed for this candidate (the owner's iPad is off-network).
  The code in this cut is identical to the media-free build that was compiled for the device
  (`BUILD SUCCEEDED`, 0 errors, `HelpTutorialClips.bundle` ABSENT, 0 `help_tutorial_*` imagesets).
- Distribution audience: **INTERNAL_ONLY** (unchanged from 220).
- Archive/signing: **PASS** (2026-09-18 20:47 KST). `ios/Reports/TestFlight221/Taption-00.02.19.xcarchive`,
  `generic/platform=iOS` destination, Release configuration, automatic signing, at the release-cut
  commit `156ad2a0a` with a clean tree. `** ARCHIVE SUCCEEDED **`, 0 errors. Log `/tmp/TF221_ARCHIVE.log`.
- IPA export: **PASS**. `ios/Reports/TestFlight221/Export/Taption.ipa` (98,289,196 bytes),
  `app-store-connect` method via `Config/ExportOptions.AppStoreConnect.plist`.
  `** EXPORT SUCCEEDED **`, 0 errors. Log `/tmp/TF221_EXPORT.log`. It is 22,639,048 bytes smaller
  than 220's IPA, which is the removed tutorial media.
- App Store Connect upload: **PASS** (2026-09-18 20:53 KST). `xcrun altool` with API key `AGB82JKGT3`
  and the owner-supplied Issuer ID. Delivery UUID `fe5ed880-2c59-4952-a1a9-8d5446d686a1`,
  "UPLOAD SUCCEEDED with no errors", 98,289,196 bytes transferred.
  Log `ios/Reports/TestFlight221/upload.log`.
- Apple-side processing status was **not** captured for this delivery: unlike 220, `altool`
  returned immediately after the transfer without printing the `PROCESSING` poll and the
  `BUILD-STATUS` block. The delivery UUID above is the proof of acceptance; the build's
  processing state and its appearance in TestFlight should be confirmed in App Store Connect.
