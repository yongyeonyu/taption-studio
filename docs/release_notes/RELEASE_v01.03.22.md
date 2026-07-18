# RELEASE v01.03.22

Release app version: `01.03.22`
Document version: `01.03.22-ios`
App build number: `354`

Status: `CODE_REVIEW_FIXES_REFACTOR` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Scope (owner: code review + refactoring — adversarial-review fixes)

Two adversarial reviews of the unverified 350/351/352 work. No confirmed bug in
351/352 (cache staleness hunt came up clean via invariants); fixes below.

Correctness (350 cut-boundary):
- fix(nle): block-cache `ClipSignature` (WaveformPanelView) now includes the
  `canHealJoin` source fields (sourceInstanceID/URL/start/end/mediaFrameCount/fps)
  so `deletableTrailingBoundary` refreshes on a source-level change (relink,
  re-analysis) that leaves timeline frames untouched.
- fix(nle): `deletableTrailingBoundary` now pairs each clip with the next SAME-TRACK
  clip (the merge engine groups per-track), avoiding a wrong/missing ✕ on
  multi-video-track timelines. No-op for single-track.
- fix(nle): the ✕ cut-boundary control sits at the top of the rail with an explicit
  zIndex, so it no longer overlaps the vertically-centered clip trim handles / seek
  zone.

Refactor / cleanup:
- refactor(nle): extract the duplicated clip-seam join closure into one
  `EditorCanvasView.deleteNLEClipCutBoundary(atSeamFrame:)` helper (was inlined 3×).
- refactor(perf): delete the now-dead `SubtitleSignature` struct (351).
- refactor(timeline): rename production-dead misnomer `materializesTextAndEditBodies`
  -> `materializesEditBodies` (352; text was decoupled — it gates edit bodies only).

Needs Dex compile-verify + device test (bundled with the 350/351/352 device pass).
