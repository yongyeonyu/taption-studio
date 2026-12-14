# Multiplatform support plan (iPad, Mac, iPhone, iPhone Duo)

Record `MACCAT1205`. Nothing here is in a public build. Stage 1 progress:
the app builds and launches for Mac Catalyst from `main` (2026-12-13); the
shipped iPad app keeps `UIDeviceFamily` `[2]`.
Owner-facing plan: https://claude.ai/artifact/Uu8eRnHrMVMaBm9CXZ8kJj

## Owner decisions (2026-12-05)

1. The App Review resubmission stays **iPad-only**. Other devices arrive by
   update after approval. A device family cannot be removed once released, so
   no TestFlight or review build may enable another family or Mac Catalyst
   before the owner schedules it.
   Update 2026-12-13: the owner had the Mac Catalyst switch merged into
   `main` (`MACCAT1205` M2). The iPad app's `UIDeviceFamily` stays `[2]`;
   the Mac app appears on the App Store only when the macOS platform is added
   in App Store Connect and a Mac build is uploaded, which stays the owner's
   step.
2. Mac support is **Mac Catalyst from the start**, not "iPad app on Apple
   silicon" (which was the recommendation) and not a native macOS rewrite.
3. Order: **Mac, then iPhone, then iPhone Duo** (the foldable released
   2026-10-23: 5.4-inch outer, 7.6-inch inner display).
4. **One purchase covers every device, price unchanged** (Universal Purchase;
   the Catalyst app keeps the iPad bundle ID). This supersedes the earlier
   "US$19.99 when iPhone ships" note in `ACTION_ITEMS.md` `RB-002`/2B.

## What blocked a Catalyst build (resolved 2026-12-13)

All three items below are now in `main` (`MACCAT1205`):

- The app target now sets `SUPPORTS_MACCATALYST = YES` and
  `TARGETED_DEVICE_FAMILY = "2,6"` (the shipped iPad App Store build stays
  iPad-only until macOS is added in App Store Connect).
- All six binary XCFrameworks now carry an arm64 Catalyst slice
  (`ios-arm64-maccatalyst`, Apple-silicon Macs; see table below).
- App source now carries Catalyst conditionals for iOS-only surfaces.

## Catalyst slices

Each slice is added by a script that compiles only the Catalyst slice, copies
the shipped iOS slices unchanged and compares them before replacing the
artifact. The sealed runtimes keep their source lock, contract version and
embedded metadata; only the XCFramework `Info.plist` and the new slice enter
the binary lock.

| Artifact | Script | State |
|---|---|---|
| TaptionAOMCodecs | `ios/ThirdParty/aom-codecs/Scripts/add_catalyst_slice.sh` | Slice in the tree; iOS binaries byte-identical |
| TaptionWebMCodecs | `ios/ThirdParty/webm-codecs/Scripts/add_catalyst_slice.sh` | Slice in the tree; iOS binaries byte-identical |
| TaptionWaveformRuntime | `ios/Scripts/add_catalyst_slice_taption_waveform_runtime.sh` | Slice in the tree; `--verify-existing` passes including a Catalyst consumer typecheck |
| TaptionDav1d | `ios/Packages/TaptionDav1d/…` via `ios/ThirdParty/dav1d/Scripts/add_catalyst_slice.sh` | Slice in the tree (2026-12-13); iOS binaries byte-identical |
| TaptionWebRTCAPM | `ios/ThirdParty/WebRTCAPM/Scripts/add_catalyst_slice.sh` | Slice in the tree (2026-12-13); iOS binaries byte-identical; checksum in `SOURCE.md` |
| TaptionCutAnalysisKit | `ios/Scripts/add_catalyst_slice_taption_cut_analysis_runtime.sh` | Slice in the tree (2026-12-13), contract 1.4.0; iOS and macOS slices byte-identical |

Notes for the last three slices (finished 2026-12-13):

- dav1d needs `meson` and `ninja` (installed with Homebrew on the build Mac,
  owner-approved 2026-12-05).
- WebRTC APM needs `WEBRTC_APM_SOURCE` pointing at the pinned upstream commit
  in `ios/ThirdParty/WebRTCAPM/SOURCE.md`; meson fetches the abseil-cpp wrap.
  Record the Catalyst library checksum in `SOURCE.md` when the slice lands.
- The cut-analysis build script is part of the distribution-policy hash
  embedded in every slice, so the slice script leaves that script untouched.
  Its `--verify-existing` does not cover the Catalyst slice.
- The Swift slices of the two sealed runtimes use the versioned
  (`Versions/A`) framework layout, because a Catalyst app embeds and signs
  them as macOS bundles.
- The scripts take the build lock only around `xcodebuild -create-xcframework`.
- The AOM, WebM and dav1d Catalyst slices also use the versioned layout
  (2026-12-13): Xcode refuses to embed a shallow framework in a Mac Catalyst
  app. Their iOS slices keep the shallow layout and stay byte-identical.
- WebRTC APM is configured with `-Dneon=enabled`: upstream's `auto` value
  leaves NEON off, while the shipped iOS library has the NEON paths.

## Stages

| Stage | Work | Done when |
|---|---|---|
| 0 | iPad-only resubmission, no change from this plan | Approved |
| 1 | Finish the three slices; enable Catalyst on the app target; fix compile errors; Mac menus, window sizes, shortcuts, file import/export, microphone | The app builds for Mac Catalyst and passes a hands-on Mac checklist |
| 2 | iPhone: `ACTION_ITEMS.md` Phase 6 and checklist 2B on the shared iPhone 11 Pro (announce to the owner before any device action) | One candidate passes 2A and 2B |
| 3 | iPhone Duo: replace the 71 `userInterfaceIdiom` branches with size-based layout so the unfolded inner display gets the wide layout; keep edit state across fold and unfold; check closed, half-open and open postures in the simulator | Fold and unfold never lose playhead, selection or undo |

### Stage 1 progress (2026-12-13, merged to `main` at the owner's word)

- The app builds for Mac Catalyst (Debug, arm64) and opens its first-run
  screen on this Mac. Settings on the app target only: `SUPPORTS_MACCATALYST`,
  device family `2,6`, the iPad bundle ID kept, Mac minimum macOS 26
  (`TranslationSession` needs it), and dead-code stripping for the Mac SDK.
- The iOS link also loads two copies of seven WebRTC signal-processing
  functions (`CTaptionVADRuntime` and the APM library); it links because iOS
  strips dead code. The Mac build now does the same. Removing the duplicate
  copy is separate work.
- Source changes are Mac-only conditions: `import CoreAudio` in five audio
  files, and the iPad continued-processing background task is skipped on Mac
  (the plain background task stays) in the export and analysis coordinators.
- Not done: Mac menus, window sizes, shortcuts, file import and export,
  microphone, and the hands-on Mac checklist.

Relation to other work: the layer timeline spends the most iPhone height, so
its design sets the iPhone and Duo height budget; timeline core stays under
one writer, so stages 2 and 3 start after the layer timeline merges. New
screens should choose layout by size, not by device idiom.

## Owner-side steps

App Store Connect: add the macOS platform to the existing app record for
Universal Purchase, Mac screenshots and review notes, and the device family
change at the iPhone release.
