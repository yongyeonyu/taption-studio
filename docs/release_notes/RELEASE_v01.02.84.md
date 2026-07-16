# RELEASE v01.02.84

Release app version: `01.02.84`
Document version: `01.02.84-ios`
App build number: `316`

Status: `GREEN_BEAN_VISIBILITY_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Keeps the green playhead selection bean visible while the playhead crosses
  subtitle/clip diamond handles during playback (owner-reported flicker). The
  bean's visibility anchor no longer depends on split viability, which goes
  nil within minimumSideFrames of each boundary; it anchors to the containing
  segment/clip instead. Split commits still validate through the splittable
  target, so the minimum-side-length invariant is unchanged.
