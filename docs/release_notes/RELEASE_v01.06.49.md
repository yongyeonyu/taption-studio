# Taption 01.06.49 (681)

- Release app version: `01.06.49`
- Document version: `01.06.49-ios`
- App build number: `681`

This candidate replaces the video stage's non-functional SwiftUI drag guard
with physical-window gesture ownership. It carries forward the verified
build-680 portrait status-log layout and the earlier editor synchronization,
pinch-vector and Home-settings fixes.

## Video-stage vertical gesture ownership

- A direct one-finger vertical pan that begins inside the rendered video stage
  is recognized at the live `UIWindow`, so it cannot be reassigned to the
  neighbouring subtitle editor's backing scroll view.
- Horizontal movement, Canvas-adjust mode, the trailing volume lane and both
  bottom resize corners remain outside this guard and keep their existing
  interaction semantics.
- Incoming and outgoing SwiftUI stage instances use owner tokens, preventing a
  stale stage teardown from removing the current window recognizer.
- `video_surface_drag_ownership_installed` records the live stage geometry.
  `video_surface_drag_ownership` records the physical begin/end phases with
  `source=window_pan`.

## Carry-forward behavior

- Portrait mode shows only the newest bottom status-log entry and wraps long
  messages; landscape keeps three single-line entries.
- Normal-mode fast drag keeps video, ruler, waveform, clip and subtitle lanes
  on one project frame.
- Pinch keeps subtitle glyphs and boundary arrows as fixed-size retained
  vectors, with arrows visible on every segment.
- Home interface settings remain active after a project opens.

## Required gates

- Run the version validator and the release checkpoint test.
- Run `VideoSurfaceDragOwnershipPolicyTests` and
  `VolumeSliderInputExclusivityTests` on the simulator and prove executed
  counts from the resulting xcresult.
- Pass a serialized generic iOS Release build.
- Commit and push the complete bump, then install that exact commit on the
  connected iPad and read back `01.06.49 (681)`.
- On the representative project, vertically swipe the central video stage and
  verify the subtitle editor does not move. Confirm the same session contains
  `video_surface_drag_ownership` begin/end events without a corresponding
  subtitle-editor scroll write.

## Evidence status

- Focused build-681 simulator result:
  `ios/Reports/video-surface-drag-ownership-681-20260730T181021Z/Build681FocusedTests.xcresult`:
  11 passed, 0 failed, 0 skipped. This covers the new video-stage policy, the
  existing volume-slider exclusivity contract and the release checkpoint.
- Version validation and repository documentation validation passed for
  `01.06.49 (681)`.
- The serialized generic iOS Release build passed. Its log is
  `ios/Reports/video-surface-drag-ownership-681-20260730T181021Z/generic-release-build.log`.
- The automated evidence proves compilation and policy contracts. It does not
  prove physical touch routing.
- Connected-iPad install/readback and owner-observed physical behavior remain
  pending for build 681.
