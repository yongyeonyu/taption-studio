# Taption 01.06.51 (683)

- Release app version: `01.06.51`
- Document version: `01.06.51-ios`
- App build number: `683`

This candidate fixes the remaining video-stage vertical-drag ownership failure
reported on the exact build 682 physical iPad install.

## Video-stage gesture isolation

- A direct touch that begins inside the visible video stage freezes competing
  scroll surfaces before SwiftUI can publish a subtitle-list offset.
- The window-owned vertical pan keeps the video touch inside the player and
  restores every affected scroll surface to its sampled enabled state and
  exact content offset when the gesture ends or fails.
- Touches that begin in the subtitle panel remain owned by that panel, so its
  intended vertical scroll still works after the video recognizer resets.
- Video-stage ownership remains disabled in Canvas adjustment mode and
  preserves the volume rail and corner-control exclusions.

## Required gates

- Run version and localization validation plus the release checkpoint.
- Pass the focused video-stage policy and interaction regressions.
- Pass a serialized generic iOS Release build.
- Commit and push the complete candidate before installing that exact commit.
- Install and read back `01.06.51 (683)` on the connected iPad and iPhone.
- Confirm the video-stage vertical swipe stays isolated while the subtitle
  panel itself still scrolls on both physical devices.

## Evidence status

- Simulator video-stage vertical-pan isolation passed 1/1: 12 visible subtitle
  rows stayed at exactly 0.0 pt delta both immediately and after settling, and
  the playhead stayed on frame 0.
- The same interaction test proved the subtitle panel still scrolls after the
  video recognizer resets.
- Video-stage ownership policy tests passed 2/2.
- Version/localization validation passed and the serialized generic iOS
  Release build produced a signed `01.06.51 (683)` app. Its log is
  `ios/Reports/release-build-683-20260731T071000Z/generic-release-build.log`.
- Current-build App Store screenshot captures passed 1/1 on both the iPad and
  iPhone simulator lanes. Each family has six accepted-size, no-alpha images;
  the local submission packet passed `--require-ready`.
- Pushed-SHA install/readback and physical behavior remain pending.
