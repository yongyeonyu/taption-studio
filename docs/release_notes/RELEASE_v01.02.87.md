# RELEASE v01.02.87

Release app version: `01.02.87`
Document version: `01.02.87-ios`
App build number: `319`

Status: `POST_V318_CLEANUP_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Resolves the Swift 6 actor-isolation warning in
  TimelinePlaybackRenderClockPublishPolicy: the MainActor device default for
  display-rate scroll is now resolved inside the MainActor body instead of a
  (nonisolated) default-argument expression. No behavior change.
- Version bump so the tree stays installable over the device's verified
  01.02.86 (318).
