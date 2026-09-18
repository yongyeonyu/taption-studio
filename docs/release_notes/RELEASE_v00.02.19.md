# Taption 00.02.19 (222)

- Release app version: `00.02.19`
- Document version: `00.02.19-ios`
- App build number: `222`
- Request: ship the 2026-09-19 full-project review follow-up — a shared file-support
  package, three stability fixes, and the contract-test repair — on top of the
  tutorial-media removal that 221 already carried. Build 221 is uploaded, so this
  is a re-cut of the same marketing version at a higher build number.
- Candidate source: the 222 release-cut commit; archive and exported IPA provenance
  must be checked against its SHA.
- Shipping cut-analysis runtime remains sealed 1.3.4.
- Inherited from 220, unchanged: the transport row reorder (play → tab-timing "I" → pencil),
  visually confirmed by the owner on the iPad.

## Changes in 222

- **New local package `ios/Packages/TaptionFileSupportKit`** (Foundation-only, no app
  dependencies): `TaptionFileSystemRootLocator`, `TaptionDirectoryMaterializer`,
  `TaptionJSONFileStore` + `TaptionJSONEncodingStyle`. Wired into the pbxproj for the app
  and both test targets.
  - Why: the same "resolve a writable directory, then read/write JSON there" block was
    open-coded at seven call sites, each with a slightly different fallback chain.
  - **The fallback order is a parameter, not a default.** `documentsThenApplicationSupportThenTemporary`,
    `applicationSupportThenTemporary`, `documentsThenTemporary` are three explicit cases.
    Unifying them would have moved Whisper DeviceProof / ProgressiveProof data from
    Application Support into Documents, which is user-visible in the Files app and is
    backed up — a behaviour change, not a cleanup. Each of the 7 call sites keeps its
    original chain 1:1.
- **Stability fixes (3):**
  - `WhisperRecognitionBackendCatalog.primary` no longer force-unwraps
    (`descriptor(for:)!`). It degrades to `v1RuntimeCandidates.first` and then to an inert
    `driftFallbackDescriptor`, so a catalog edit that drops the primary ID can no longer trap.
  - `writeWhisperMenuModelInstallInfo` no longer swallows the write with `try?`; a failure
    now emits `whisper_menu_model_storage_failed` to the diagnostics log. The write still
    fails the same way — only the silence is gone.
  - The Taption project export guard now sets a failure status and logs
    `project_save_failed` instead of leaving "Preparing Taption project..." on screen forever.
- **Contract test repaired:** `EditorInputCallbackVisibilityContractTests` sliced
  `SharedEditorBottomMenuViews.swift` up to `title: "I"`. Commit `732d7ed0d` moved the
  tab-timing control in front of the pencil, so that end token no longer followed the start
  and the test threw instead of asserting. It now ends at the next `VideoTransportButton(`,
  which is order-independent. Both ordering assertions are still true.
- **Version contract completed for 222.** `AppVersion.initialBuildNumber` and the four
  release-checkpoint literals in `TaptionTests.swift` now read `222`, and
  `TaptionFileSupportKit` is registered in the dependency version catalog
  (`Sources/TaptionFileSupportKit/TaptionFileSupportKitVersion.swift`, `01.00.00`;
  `Taption/Resources/DependencyVersions.json` is generated, 48 entries). Without these,
  `Scripts/validate_version.sh` fails on the build-number mismatch and on
  "package has no version owner".

## Build 221 (superseded, already uploaded)

- The 15 `help_tutorial_*` imagesets and `HelpTutorialClips.bundle` shipped in 220 are
  removed (commit `02e48c3aa`). Tutorial pages render text-only, exactly as before the
  capture campaign.
  - Why: a real device crash report (`Taption-2026-09-18-091502.ips`) shows
    `HelpTutorialClipPlayer.makeUIView` building `AVPlayerItem(url:)` synchronously on the
    main thread, blocking in a FigXPC round trip; the app was killed with
    `FRONTBOARD 0x8BADF00D`. The clips only existed from 220 onwards.
  - No code change was needed: `HelpTutorialMediaPolicy.clipURL(for:)` returns `nil` when
    the bundle is absent and `HelpTutorialPageView.mediaSection` falls back to `EmptyView()`.
- **The project-open stack-overflow crash (crash B) is fixed in this version**, but by
  commits that landed after 221 was uploaded (`26dc2bb1b`): `GlobalKeyboardShortcutResponder.next`
  now returns `window ?? super.next`, which detaches the responder chain from
  `_UIHostingView` so a UIKit first-responder move can no longer force a synchronous SwiftUI
  update on top of an in-flight render. Validated on the iPad: 3 relaunches × 75 s alive,
  zero new crash reports.
- Local share-sheet fallback when iCloud log export is unavailable (`37d2b30d4`).

## Verification

- Package standalone: `swift test` **10/10** (`TaptionFileSystemRootLocatorTests`,
  `TaptionJSONFileStoreTests`).
- `TEST BUILD SUCCEEDED`, 0 errors.
- Targeted simulator run **720 passed / 0 failed** (`TaptionFileSupportMigrationTests`,
  `WhisperRecognitionSkeletonTests`, `SpeakerDiarizationEngineSelectionTests`,
  `ContentViewModelTests`).
- Boundary/architecture suites **29/29**; perf + asset-store suites **65/65**;
  transport contract suites **24/24**.
- Full lane (`ulimit -n 10240`): **6,936 tests / 518 suites / 6,927 passed / 9 failed
  (10 issues)**. 8 of the 10 are the documented timing/load baseline
  (`SubtitleMultilineTextInputViewTests` 2, `WaveformExtractionMainActorOffloadTests` 2,
  `ProjectFolderImportSafetyTests` 2, `MainActorAvailabilityProbeTests` 1,
  `TimelineRetainedSurfaceAccessibilityFrameTests` 1); the other 2 are *discovery* failures
  (`EditorAccentCyanSweepSourceTests` short source walk,
  `TimelineSegmentVectorSurfaceCostCurveTests` missing `latest.jsonl`). None traces to the
  review/refactor commits.
- Version contract: `Scripts/validate_version.sh` green, including the release-checkpoint
  literals in `TaptionTests.swift`.

## Deferred

- **The JSON encoder dedup (40 files) was reverted, not shipped.** The mechanical rewrite
  onto `TaptionJSONFileStore.makeEncoder(_:)` compiled cleanly but could not be shown safe:
  `TaptionTemporaryWorkspaceTests` failed after it and not before. That suite is
  non-deterministic on identical builds (0 / 4 / 10 / 20 failures), so no causal link was
  established *or* excluded, and an unproven 40-file change does not belong in a release cut.
  The package API is kept so the migration can be done one store at a time.

## Known issues carried into this candidate

- The per-slide 12-frame real-UI captures are still missing (B11); only
  `help-touch-widget-slide-1` has a recording. Producing them needs a gesture-replay driver
  the app does not have.
- Tutorial step copy is still untranslated (`help_tutorial.json`: Korean 0 of 201).
- Three behaviours can only be confirmed by the owner on the iPad: the diagnostics-log
  share sheet appears; hardware-keyboard shortcuts still fire; project export terminates
  rather than hanging.

## Evidence status

- Physical-device install: **PASS** for this build. iPad `00008112-000964980E45401E`,
  3 relaunches × 75 s all alive (PID 944 / 945 / 946), **zero new `.ips`** — the only crash
  reports on the device are 5 that predate the crash-B fix. This specifically proves the
  Whisper model-path refactor resolves correctly at runtime.
- Distribution audience: **INTERNAL_ONLY** (unchanged from 220).
- Archive/signing: **PASS** (2026-09-19 07:14 KST). `ios/Reports/Archives/Taption-222.xcarchive`
  (00.02.19 / 222), `generic/platform=iOS` destination, Release configuration, automatic
  signing, `DERIVED_DATA_PATH=/tmp/DD917`. `** ARCHIVE SUCCEEDED **`, 0 errors.
  Log `ios/Reports/Logs/testflight-archive.log`.
  - This is the **second** archive at build 222. The first was taken before the version
    contract was completed, so its `AppVersion.initialBuildNumber` still read 221; it was
    replaced, not uploaded.
- IPA export: **PASS** (2026-09-19 07:15 KST). `ios/Reports/TestFlightExport222/Taption.ipa`
  (98,295,348 bytes), `app-store-connect` method via
  `Config/ExportOptions.AppStoreConnect.plist`, `testFlightInternalTestingOnly`.
  `** EXPORT SUCCEEDED **`, 0 errors. Log `ios/Reports/Logs/testflight-export.log`.
- App Store Connect upload: **PENDING — BLOCKED ON THE OWNER.** The archive and the signed
  IPA are complete; `xcrun altool` additionally needs the App Store Connect **Issuer ID**
  (a UUID) alongside key ID `AGB82JKGT3` (team `4FWG8XXYM7`). The `.p8` key lives outside
  the repo at `~/.appstoreconnect/private_keys/AuthKey_AGB82JKGT3.p8`, but the Issuer ID is
  owner-held and is deliberately stored nowhere in this repo. Once supplied:
  `cd ios && ASC_API_KEY=AGB82JKGT3 ASC_API_ISSUER=<UUID> IPA_PATH=$PWD/Reports/TestFlightExport222/Taption.ipa bash Scripts/upload_testflight.sh`
  (or open the archive in Xcode Organizer → Distribute App, which needs no API key).
- Build 221 of this version was uploaded earlier and accepted: delivery UUID
  `fe5ed880-2c59-4952-a1a9-8d5446d686a1`, "UPLOAD SUCCEEDED with no errors", 98,289,196 bytes
  (log `ios/Reports/TestFlight221/upload.log`). Apple-side processing was not captured for it.
