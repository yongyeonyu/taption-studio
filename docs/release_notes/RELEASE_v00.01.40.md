# Taption 00.01.40 (141)

- Release app version: `00.01.40`
- Document version: `00.01.40-ios`
- App build number: `141`
- Engine contract: `01.18.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`
- Bottom-menu policy package: `TaptionBottomMenuKit`
- Speech policy package: `TaptionSpeechPolicy 01.02.00`

## Changes

- Makes dissolve subtitle projection reversible: initial insertion adjusts
  subtitle frames once, later duration resizing leaves them unchanged, and
  removal restores their exact original IDs, count, and frame ranges.
- Keeps single and multiple dissolve video composition, subtitle activity,
  playhead position, and total project duration on one frame-exact projection.
- Separates clip cutting from transition creation and restores frame-correct
  cut placement, hard-cut handles, transition selection, and resize behavior.
- Restores subtitle-time Apply, bidirectional subtitle movement, stable drag
  geometry, chapter popup parity, and original-source fullscreen playback.

## Evidence status

- Candidate source `9e5639fbe82f7cbf9126bc871bd318efde44bf06`
  contains the admitted app behavior source at
  `83c39b6c1e6fe8d4897fb3e7438915145b9d18a4`; the candidate cut changes only
  the complete app version/build owners, the active release note, and the live
  handoff queue.
- The admitted source passed the focused simulator regression set `29/29`, the
  TaptionCoreEngine transition set `8/8`, the serialized arm64 iPad simulator
  build, and the in-app single/multiple dissolve runtime scenario with zero
  failures. Localization, documentation, version, and diff checks pass for this
  cut.
- The signed Release candidate builds, installs, and launches on the connected
  12.9-inch iPad Pro running iPadOS 26.6. Built provenance identifies candidate
  source `9e5639fbe82f7cbf9126bc871bd318efde44bf06`; installed-app and current launch
  readback report `com.taption.studio` and version `00.01.40 (141)`.
- Owner-finger verification and TestFlight/App Store distribution remain
  separate, unrequested gates.
