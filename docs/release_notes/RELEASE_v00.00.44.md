# Taption 00.00.44 (45)

- Release app version: `00.00.44`
- Document version: `00.00.44-ios`
- App build number: `45`
- Engine contract: `01.06.00`

This candidate preserves Cut Analysis subtitle snapping through the final source
projection and closes the reported timeline-drag presentation defects without
changing source FPS, subtitle frame boundaries, or export timing.

## Changed

- Cut Analysis now records automatic subtitle-edge snaps in source-subtitle
  overlays before its final clip commit, so the final projection no longer
  restores pre-snap timing. The Cut Analysis tab also exposes a separate
  Subtitle Auto Snap command when clips and subtitles already exist.
- Paused timeline drags keep the same detailed Metal waveform before, during,
  and after interaction while compensating the measured one-display-generation
  presentation delay. Playback, pinch, idle state, and the exact release frame
  remain on the canonical unmodified timeline packet.
- The opaque edit-session subtitle tile now owns its visible outline, with the
  existing SwiftUI diamonds remaining above it during boundary drags.
- The avatar picker lists only the 16 detailed pixel avatars plus imported
  images and None. Legacy avatar tokens remain renderable for existing projects
  but are no longer selectable.
- Settings footer actions retain the same button metrics and effective 14 pt
  lower inset as Auto Caption instead of being compressed against the popup
  edge.
- The repository change-scope firewall now forbids unrequested refactors or UI
  changes, and the Pexels stock-video concept is recorded as an unscheduled
  product idea only.

## Evidence status

- The focused Cut Analysis, source-subtitle projection/undo, waveform
  presentation, edit-outline, avatar-picker, popup-footer, menu, and release
  checkpoint suites passed 147 of 147 tests.
- The complete unit run executed 6,168 tests: 6,149 passed, 17 failed, and 2
  were skipped. Two run-only waveform/accessibility failures passed an immediate
  isolated recheck; the remaining 15 are the existing out-of-scope architecture,
  media/metadata fixture, geometry/performance, styling, and playhead-shape
  checks.
- Localization source/generated-resource consistency, documentation, version,
  and patch-whitespace checks passed. Signed archive, bundle readback, and
  TestFlight upload are performed from the clean release commit.
