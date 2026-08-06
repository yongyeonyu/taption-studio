# Taption 00.00.49 (50)

- Release app version: `00.00.49`
- Document version: `00.00.49-ios`
- App build number: `50`
- Engine contract: `01.06.00`

This candidate fixes the subtitle-style popup crash and removes retained-waveform
rehosting during live trackpad translation so the waveform follows the subtitle
segment on the shared render clock.

## Changed

- Type-erased the subtitle-style popup tab boundary to avoid SwiftUI metadata
  recursion when opening the subtitle menu on iPad.
- Retained the existing waveform page during live frame translation; only actual
  content invalidation rehosts the page, while release still performs one final
  re-anchor.
- Added focused regression coverage for both behaviors.

## Evidence status

- Focused simulator tests passed for `SubtitleStylePopupViewTests` and
  `TimelineRenderSpineTests`.
- Connected-iPad build, install/readback, and fresh physical drag/menu checks are
  separate delivery gates.
