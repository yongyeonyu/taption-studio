# Taption 01.05.68 (600)

- Release app version: `01.05.68`
- Document version: `01.05.68-ios`
- App build number: `600`

## Terminal scrub seek preemption

- Keeps the existing exact-frame drag and release contract while allowing a
  release request to cancel an obsolete in-flight preview seek.
- Prevents long-GOP media from serially decoding the stale preview frame and
  then the committed release frame after finger-up.
- Reuses an in-flight decode when its frame and tolerance already match the
  terminal request, avoiding unnecessary cancellation and re-submission.
