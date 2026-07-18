# RELEASE v01.03.31

Release app version: `01.03.31`
Document version: `01.03.31-ios`
App build number: `363`

Status: `OWNER_UI_ALIGNMENT_AND_PROJECT_BROWSER` / `CONNECTED_IPAD_INSTALLED` / `NOT_UPLOADED`

## Scope

- The subtitle-editor/timeline boundary uses one canonical thin separator
  instead of stacking a second waveform-side rule.
- Software-keyboard edit mode raises the touch surface, centers the video in
  its reserved box, and wraps subtitle-editor text within the available row
  width.
- Subtitle time tags are centered, editor search/close controls align to the
  Del rail, and normal-mode video content snaps to the leading edge while the
  volume control remains available in the trailing space.
- The time/frame widget is now an exclusive location choice: playhead or video
  widget. At the playhead it sits immediately to the left, while the subtitle
  preview sits immediately to the right.
- Zoom and special-control margins share one spacing metric.
- Project cards show a 16:9 thumbnail decoded near the project's last edited
  playhead frame, the project title, and its last edited time in the same
  in-app popup presentation style as other editor popups.
- Selected NLE clip trim arrows are omitted during playback and materialize
  again only after playback stops, avoiding playback-time interaction-chrome
  construction.

## Automated coverage

- Editor settings persistence and legacy migration.
- Time/frame and subtitle-preview playhead placement.
- Video source-aspect leading/center alignment.
- Software-keyboard edit-mode frame allocation.
- Subtitle editor width-aware Korean wrapping and centered time tags.
- Unified touch-control margins and playback-time clip-arrow visibility.
- Project browser last-playhead thumbnail descriptor and recent metadata.

## Verification

- `validate_version.sh`: PASS (`Version OK: 01.03.31`)
- Focused Swift tests: **213/213 PASS**, xcresult:
  `ios/Reports/TestResults/v363-owner-ui-focused-20260718.xcresult`
- Focused simulator XCUI: **2/2 PASS**, xcresult:
  `ios/Reports/TestResults/v363-owner-ui-xcui-20260718.xcresult`
  - shared project-popup chrome/actions and 16:9 thumbnail cards;
  - software-keyboard landscape control placement below global segments.
- Generic iOS build: PASS:
  `ios/Reports/Logs/v363-generic-build.log`
- Connected iPad device build/install/launch: PASS:
  `ios/Reports/Logs/v363-device-build.log`,
  `ios/Reports/Logs/device-install.log`,
  `ios/Reports/Logs/device-launch.log`
- Connected iPad readback: PASS,
  `com.taption.app 01.03.31 (363)`:
  `ios/Reports/Logs/v363-device-readback.log`
