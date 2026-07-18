# RELEASE v01.03.29

Release app version: `01.03.29`
Document version: `01.03.29-ios`
App build number: `361`

Status: `OWNER_UI_LAYOUT_ALIGNMENT` / `DEVICE_VERIFIED` / `NOT_UPLOADED`

## Scope

### Normal mode default

- The subtitle editor and video player open on an exact screen-center horizontal split.
- The video panel is flush with the top and side bounds and derives its height from the loaded source aspect ratio, with a 16:9 fallback.
- The subtitle scroll divider, fixed playhead tail, and visible `ㄴ` corner share the exact 50% X anchor.
- Edit-mode resizing no longer writes its left-rail width back into the normal-mode split.

### Software-keyboard edit mode

- The video player is left-anchored and the subtitle editor fills the same left rail below it.
- The mirrored bottom-right `ㄴ` handle resizes the video and subtitle-editor rail together, stopping at the centered playback reservation.
- The ruler, waveform, subtitle-detail track, and global-canvas physical bounds snap to the video rail and share one canonical viewport projection.
- The playback transport remains centered; zoom and special controls occupy the right rail below the global canvas.
- The redundant edit-mode top reservation is removed, and all controls remain above the visible software keyboard edge.

### Permanent lane projection contract

`TimelineViewportCanvas` accepts one canonical lane viewport width. Ruler/waveform
and detailed subtitle lanes use that width for content sizing, offset, playhead,
scrubbing, and frame-to-X projection even if a local SwiftUI container reports a
different width. DEBUG accessibility diagnostics expose viewport/content/offset/
playhead/frame coordinates for simulator and physical-device proof.

## Verification

- `validate_version.sh`: PASS (`01.03.29 (361)`)
- Focused Swift tests: `95/95 PASS`
  - `ios/Reports/Tests/ui361-final-focused-195635.xcresult`
- Simulator XCUI, hardware keyboard connection disabled:
  - normal-mode center and shared projection: `1/1 PASS`
    - `ios/Reports/Tests/ui361-normal-center-xcui-bundled-195910.xcresult`
  - software-keyboard edit layout: `1/1 PASS`
    - `ios/Reports/Tests/ui361-edit-layout-xcui-195229.xcresult`
- Generic/device build: PASS
  - app: `~/Library/Developer/Xcode/DerivedData/taption-eqnrshdxlcillvbnfybcyxodkgzi/Build/Products/Debug-iphoneos/Taption.app`
  - source metadata: `01.03.29 (361)`
- Connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2:
  - install, launch, and app readback: PASS (`com.taption.app 01.03.29 (361)`)
  - normal-mode exact 50% anchor plus physical L-handle drag: `1/1 PASS`
    - `ios/Reports/Tests/ui361-physical-normal-center-200435.xcresult`
  - software-keyboard edit layout, mirrored handle, canonical timeline lanes,
    centered playback, and right control rail: `1/1 PASS`
    - `ios/Reports/Tests/ui361-physical-edit-layout-200838.xcresult`
  - current app-container automation log:
    - `ios/Reports/Automation/ui361-device-final/20260718-201025-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-latest.jsonl`
    - current launch entry reports `version=01.03.29`, `build=361`;
      no `status=failed`, crash, or fatal entry exists in that launch session
- The first combined physical run reached all normal-mode geometry assertions,
  then the simulator-only host diagnostics path was unavailable on-device. The
  physical harness now proves drag ownership from the actual handle frame
  movement; the isolated rerun above passes.
