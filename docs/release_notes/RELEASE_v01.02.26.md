# RELEASE v01.02.26

Release app version: `01.02.26`
Document version: `01.02.26-ios`
App build number: `258`

## Changes

- Retains subtitle-track static render blocks, render signature and fill
  primitives across playback-only geometry-content reevaluations.
- Adds a cheap text-layout preparation gate so unchanged playback ticks do not
  rebuild per-block phone eligibility or sorted focus/critical-ID arrays.
- Preserves dynamic playhead, selection and editing overlays outside the cache;
  edit, layout, LOD, drag, merge and palette authorities still invalidate the
  retained preparation immediately.

## Validation

- Connected iPad focused preparation tests `4/4 PASS`; adjacent cache/render
  tests `51/51 PASS`; `git diff --check`, generic iOS and generic Release builds
  PASS before the release bump.
- Connected-iPad Release install, current-session A/B, archive/export/upload and
  App Store Connect delivery evidence are recorded after the release candidate
  is built.
- TestFlight remains internal-only; public App Store distribution remains on
  the existing legal/product HOLD.
