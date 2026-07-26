# Taption 01.05.61 (593)

- Release app version: `01.05.61`
- Document version: `01.05.61-ios`
- App build number: `593`

## Photos-backed timeline seek candidate

- Requests PhotoKit's seek-optimized playback representation for interactive
  editing on every supported device, including high-performance iPads. The
  previous high-tier-only `.automatic` route selected the long-GOP camera
  original; the retained timeline updated within one display refresh, but
  exact final-frame video seeks measured 267–295 ms on the physical How-to
  project.
- This change is preview-only. Project clips retain their original Photos
  identifiers and runtime source identity, exact FPS/frame timing is unchanged,
  and Save/export continue to resolve the original media.
- Adds focused policy coverage for phone, medium-tier iPad and high-tier iPad.
  Physical 0/50/100% A/B evidence is required before this candidate is accepted.
