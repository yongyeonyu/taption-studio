# RELEASE v01.02.16

Release app version: `01.02.16`
Document version: `01.02.16-ios`
App build number: `248`

## Changes

- Promotes iPhone to the public Release device family while retaining the same
  editing, analysis, project, timing and export behavior as iPad.
- Adds a phone-only top-left hamburger menu before Canvas. It exposes the shared
  project/editor actions including Exit and owns the highest video-overlay touch
  priority.
- Keeps the iPhone subtitle editor viewport at three standard rows without
  truncating the stored subtitle list or text, retains the video-player top-right close
  action, and reserves a separate 64pt lane for the top main playback widget so
  it does not overlap the global canvas, zoom toolbar or touchpad.
- Makes FCPXML the sole project format. Legacy `.aissproj` files are no longer
  listed, selected or opened.
- Saves `<VideoName>.fcpxml` with `<VideoName>.assets/<VideoName>.srt`,
  `manifest.json`, and `taption-project.json`. The manifest pins every canonical
  file by relative path, role, byte size and SHA-256 plus LoRA policy identity.
- Serializes confirmed Clip Analysis boundaries as real same-source FCPXML clip
  splits. Subtitle titles remain embedded in FCPXML, while Taption-only editor,
  VAD/STT, style, speech-range, cut-evidence and graph state live in the versioned
  project JSON.
- Pins LoRA Policy `1.0.0` to the final AI Subtitle Studio source SHA-256
  `c32ba64257a9dc46c8b46e49c7a4843084872f533aa970eb809dd4e62eb68897`
  with `learning_batch_ready=true` and release eligibility enabled.

## Validation

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.02.16`.
- Generic Release iOS build: PASS,
  `ios/Reports/Logs/phone-playback-global-canvas-no-overlap-release-build-248.log`.
- iPad Air 11-inch (M4), iOS 26.5 simulator FCPXML/project suites:
  `21 PASS`, `7` removed legacy tests skipped, failures `0`.
- iPhone 16, iOS 26.5 simulator Phone layout/policy plus
  hamburger/Canvas/X/Exit/three-row/no-overlap UI tests: `42/42 PASS`.
- Final shared-policy Python tests `6/6 PASS`, Swift Package test `1/1 PASS`,
  iPad simulator Swift parity/layout suites `45/45 PASS`, and final-hash
  FCPXML manifest writer suite `4/4 PASS`.
- iPad Air 11-inch (M4) simulator Canvas menu UI smoke: `1/1 PASS`. An
  initial `Busy / preflight checks` runner launch was discarded and the same
  selector passed after a clean simulator boot.
- Connected iPhone 14 Pro install/launch/visual proof: OPEN; device unavailable.
- Connected iPad Pro 12.9-inch install/launch regression proof: OPEN; iPad is
  away, per owner direction simulator proof was used for this checkpoint.

## Proof boundary

- Build/install/launch evidence remains separate from iPhone layout touch proof
  and FCPXML round-trip/hash validation.
- AI Subtitle Studio parity is a separate repository checkpoint and is not
  closed by the Taption build alone.
