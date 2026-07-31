# Taption 01.06.65 (697)

- Release app version: `01.06.65`
- Document version: `01.06.65-ios`
- App build number: `697`

This candidate restores synchronous committed-subtitle presentation. A
completed subtitle mutation no longer waits for a later SwiftUI transaction
before the retained timeline surface receives its post-cache geometry.

## Input-callback visibility contract

- Retime, resize, move, split, merge, add, delete, undo/redo and text changes
  publish their committed post-cache subtitle snapshot to every mounted
  retained subtitle surface before the owning main-actor input callback
  returns.
- `@Published`, `objectWillChange`, SwiftUI body evaluation and render clocks
  remain reconciliation paths; none is the primary publication mechanism for
  committed shipping pixels.
- Presentation runs immediately after the timeline cache/splice is current,
  before correction learning, lint and bilingual-cache follow-up work.
- Terminal gesture geometry stays visible until the same committed revision is
  installed, so releasing a handle cannot expose an older static surface.

## Diagnostics and regression coverage

- `subtitle_committed_presentation_published` records the post-cache mutation
  revision, mounted/applied consumer counts and synchronous handoff time.
- `subtitle_segment_surface_commit_applied` records the same mutation ID and
  revision from inside the retained Core Animation surface call.
- Focused tests cover direct coordinator delivery, real retained-surface
  geometry, deletion, and model retime/move/delete publication without pumping
  the run loop.
- The editor input-callback development contract now explicitly covers
  retained UIKit, Core Animation and Metal surfaces.
- The 696 one-finger double-tap Marker & Memo behavior remains included.

## Required gates

- Pass localization, version and documentation validation.
- Execute the focused synchronous-presentation suites with nonzero execution.
- Pass the release checkpoint and a serialized signed iOS Release build.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.65 (697)` on the connected iPad.
- Correlate physical-device publish/apply diagnostics separately from install
  and readback evidence.

## Evidence status

- Localization generation/catalog, version and documentation validation pass.
- The focused simulator regression executes 22 tests with 22 passed, 0 failed
  and 0 skipped. Evidence:
  `ios/Reports/20260801-stage3-1-sync-presentation-r3.xcresult`.
- The release checkpoint executes 1 test with 1 passed, 0 failed and 0 skipped.
  Evidence: `ios/Reports/20260801-697-release-checkpoint-r2.xcresult`.
- Signed Release build, connected-iPad install/readback and physical
  publish/apply diagnostics remain pending.
