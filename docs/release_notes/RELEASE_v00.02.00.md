# Taption 00.02.00 (202)

- Release app version: `00.02.00`
- Document version: `00.02.00-ios`
- App build number: `202`
- Engine source contract: `TaptionCoreEngine 01.24.01`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Speech-server source contract: `TaptionSpeechServerCore 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- WebM codec bridge: `TaptionWebMCodecs 1.1.0`
- AV1 encoder: official `libaom 3.14.1`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.3.3`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`
- Project-format package: `TaptionProjectFormatKit 01.00.00`
- VAD runtime package: `TaptionVADRuntime 01.00.00`

## Changes

- Corrects software-keyboard frame handling and terminal Hide classification
  so editor transport controls remain hittable without losing inline focus.
- Reconciles connected and open scene sessions before app-exit cleanup.
- Restores current trackpad, recording and two-finger interaction contracts and
  prevents the video touch surface from intercepting settings popups.
- Keeps deterministic UI-test media and Whisper model-storage fixtures pinned
  through asynchronous launch hydration.
- Separates physical-only and iPhone-only UI tests from the canonical iPad
  Simulator lane.
- Maps one-finger Global Canvas dragging directly to the current finger
  position over the full project duration while keeping the detailed playhead
  centered and preserving tap, marker and pinch behavior.

## Evidence status

- Full current-source Simulator unit suite passes `7,319 / 7,321`, with zero
  failures and two intentional skips.
- Fresh iPad Air 11-inch (M4), iOS 26.5 Simulator canonical XCUITest passes
  `89 / 89`, with zero failures and zero skips.
- Focused Global Canvas current-source checks pass `79 / 79`; absolute-position
  drag and pinch regression each pass `1 / 1` on Simulator.
- Physical iPad XCUITest, install/readback, current-session logs, owner-finger
  interaction, output pixels, VoiceOver and sustained thermal behavior remain
  separate gates in `test.md` until executed for this candidate.

## Distribution gate

- `00.02.00 (202)` has not been archived, exported, uploaded or attached to a
  TestFlight group. Earlier TestFlight evidence is not inherited.
